{
  lib,
  ci-lib,
  name,
  rootConfig,
  ...
}:

let
  inherit (lib) types;

  branchType = types.submoduleWith {
    description = "Job branch configuration";
    modules = [
      {
        options = {
          triggers = {
            onPush = lib.mkEnableOption "trigger on push to branch";
            onMergeRequest = lib.mkEnableOption "trigger on merge request to branch";
            onDemand = lib.mkEnableOption ''
              using this branch as the diff baseline for on-demand pipeline
              runs (scheduled or manually triggered), which otherwise have no
              natural diff range. Equivalent to a pull request whose
              target/base branch is this one
            '';
          };

          changes = {
            paths = lib.mkOption {
              type = types.listOf types.str;
              apply = lib.unique;
              default = [ ];
              description = "Paths affecting the job.";
              example = lib.literalExpression ''[ "src/" "go.sum" ]'';
            };
          };
        };
      }
    ];
  };

  artifactUploadType = types.submodule {
    options = {
      name = lib.mkOption {
        type = types.str;
        description = "Artifact name.";
        example = "build-output";
      };
      paths = lib.mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Paths to include in the artifact.";
        example = lib.literalExpression ''[ "dist/" "result.log" ]'';
      };
      retentionDays = lib.mkOption {
        type = types.nullOr types.int;
        default = null;
        description = "Artifact retention in days. Used by both GitHub Actions and GitLab CI (as expire_in), unless overridden by gitlab-ci.expire_in.";
        example = 7;
      };
      gitlab-ci = lib.mkOption {
        type = types.submodule {
          options = {
            expire_in = lib.mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "GitLab CI artifact expiry string. Overrides retentionDays for GitLab CI when set.";
              example = "1 week";
            };
            reports = lib.mkOption {
              type = types.nullOr (types.attrsOf types.str);
              default = null;
              description = "GitLab CI report artifacts.";
              example = lib.literalExpression ''{ terraform = ".ci/terraform/plan-summary.json"; }'';
            };
          };
        };
        default = { };
        description = "GitLab CI-specific artifact upload options.";
      };
    };
  };

  artifactDownloadType = types.submodule {
    options = {
      name = lib.mkOption {
        type = types.str;
        description = "Name of the artifact to download.";
        example = "build-output";
      };
      path = lib.mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Destination path for the downloaded artifact. Defaults to the workspace root when null.";
        example = ".ci/terraform";
      };
    };
  };

  variantType = types.submodule {
    options = {
      vars = lib.mkOption {
        type = types.attrsOf types.str;
        default = { };
        description = "Matrix variables of this variant. Names must be valid shell variable names.";
      };

      changes = lib.mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = ''
          Paths affecting this variant. When none of them changed, the
          variant runs but skips its work. Empty means always do the work.
        '';
      };

      steps = lib.mkOption {
        type = types.listOf ci-lib.types.stepType;
        default = [ ];
        description = "Steps only this variant runs, before the job's own steps.";
      };
    };
  };

  expandNeedJobSet =
    need:
    if need.jobSet == null then
      {
        inherit (need) job optional artifacts;
      }
    else
      map (job: {
        inherit job;
        inherit (need) optional artifacts;
      }) rootConfig.jobSets.${need.jobSet}.jobs;
in
{
  imports = [
    (lib.mkRenamedOptionModule [ "fetchDepth" ] [ "checkout" "fetchDepth" ])
  ];

  options = {
    enable = (lib.mkEnableOption "Job") // {
      default = true;
    };

    changesKey = lib.mkOption {
      type = types.str;
      default = name;
      defaultText = lib.literalMD "the job name";
      description = ''
        Name of the job whose change-detection key this job uses instead of
        its own. Jobs sharing a key share one `DIFF_PATHS` entry (paths are
        merged), e.g. the plan and deploy jobs of one deployment.
      '';
    };

    factoryName = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      internal = true;
      description = ''
        Name of the job factory that generated this job. Set automatically
        by the stacks engine; useful for inspection and testing.
      '';
    };

    runAlways = lib.mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether the job should run regardless of dependency failure.
        Equivalent to GitLab CI's `when: always`.
        On GitHub Actions, adds `always()` to the `if` condition and guards
        required needs with `(result == 'success' || result == 'failure')` to
        avoid running when dependencies were skipped or canceled (e.g. on pull requests).
      '';
    };

    tags = lib.mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Tags associated with the job.";
      example = lib.literalExpression ''[ "gke-runner" ]'';
    };

    needs = lib.mkOption {
      type = types.listOf ci-lib.types.needsType;
      apply =
        v:
        lib.pipe v [
          (map expandNeedJobSet)
          lib.flatten
          lib.unique
          (builtins.filter (need: need.job != name))
        ];
      default = [ ];
      description = "Jobs needed by the job.";
      example = lib.literalExpression ''
        [
          { job = "build"; }
          { jobSet = "integration"; optional = true; }
        ]
      '';
    };

    triggers = lib.mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Jobs triggering the job.";
      example = lib.literalExpression ''[ "deploy" ]'';
    };

    branches = lib.mkOption {
      type = types.attrsOf branchType;
      default = { };
      description = "Branch configuration for job.";
      example = lib.literalExpression ''
        {
          main.triggers.onPush = true;
          main.changes.paths = [ "src/" ];
        }
      '';
    };

    image = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Image to use for job.";
      example = "ubuntu:24.04";
    };

    checkout = lib.mkOption {
      type = types.coercedTo types.bool (enable: { inherit enable; }) (
        types.submodule {
          options = {
            enable = (lib.mkEnableOption "git checkout of the repository") // {
              default = true;
            };

            fetchDepth = lib.mkOption {
              type = types.nullOr types.int;
              default = null;
              description = ''
                Number of commits to fetch during clone/checkout. `null` omits the
                setting, relying on the backend default (GitHub Actions: 1,
                GitLab CI: project-level Git shallow clone setting, typically 20).
                Set to `0` for a full clone with complete history.
              '';
              example = 0;
            };

            ref = lib.mkOption {
              type = types.nullOr types.str;
              default = null;
              description = ''
                Git ref (branch, tag, or SHA) to check out for this job, instead of
                the ref that triggered the pipeline.

                May reference a variable declared in job `env` or workflow env
                (e.g. a pipeline input exposed via `autoEnvInputs`) as plain
                `$VAR` or `''${VAR}`; shell forms like `''${VAR:-x}` are not
                supported. An empty value at runtime keeps the default checkout.

                GitHub Actions: passed as `with.ref` on the checkout step, with
                `$VAR` translated to `''${{ env.VAR }}`.

                GitLab CI: the ref is double-quoted in shell, so `$` is expanded.

                GitLab CI: a pipeline is bound to a single ref for every job, so
                there is no native per-job override. This is implemented as
                `git fetch origin <ref> && git checkout FETCH_HEAD`, prepended to
                the job's `before_script` after the runner's normal clone.
              '';
              example = "production";
            };
          };
        }
      );
      default = { };
      description = ''
        Git checkout settings. A bool is accepted as shorthand for
        `checkout.enable`.
      '';
      example = lib.literalExpression ''
        {
          ref = "production";
          fetchDepth = 0;
        }
      '';
    };

    commands = lib.mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Commands to be executed by the job.";
      example = lib.literalExpression ''[ "make build" "make test" ]'';
    };

    steps = lib.mkOption {
      type = types.listOf ci-lib.types.stepType;
      default = [ ];
      description = ''
        Backend-neutral steps for this job. Ordered with `commands`
        (`run` steps, at default priority, before `commands` at `mkAfter`).
        A step is a shell `run` command, a `block` reference into the
        pipeline's `stepBlocks`, or a raw `github-actions`/`gitlab-ci` step.
      '';
      example = lib.literalExpression ''
        [
          { run = "make build"; }
          { block = "nix-cache"; inputs.key = "cargo"; }
        ]
      '';
    };

    variants = lib.mkOption {
      type = types.attrsOf variantType;
      default = { };
      apply =
        variants:
        let
          names = lib.unique (lib.concatMap (v: lib.attrNames v.vars) (lib.attrValues variants));
          invalid = lib.filter (n: n == "variant" || builtins.match "[A-Za-z_][A-Za-z0-9_]*" n == null) names;
          # Names end up in GitHub expressions, process names and change keys.
          invalidVariants = lib.filter (n: builtins.match "[A-Za-z0-9_.-]+" n == null) (
            lib.attrNames variants
          );
        in
        lib.pipe variants [
          (lib.throwIf (invalid != [ ])
            "job ${name}: invalid variant var names ${toString invalid} (need shell names, `variant` is reserved)"
          )
          (lib.throwIf (
            invalidVariants != [ ]
          ) "job ${name}: invalid variant names ${toString invalidVariants} (allowed: A-Z a-z 0-9 _ . -)")
        ];
      description = ''
        Render this job as a matrix: one run per variant. Reference a
        variable in any job string with `ci-lib.variants.ref "<name>"`;
        it renders as `''${{ matrix.<name> }}` (GitHub Actions) or
        `''${<name>}` (GitLab CI). Every variant also gets the variable
        `variant`, holding its name.

        Usually set by a job factory with `mode = "matrix"`. process-compose
        runs one process per variant (`<job>_<variant>`) plus a `<job>`
        process completing after all of them; `changes` is ignored there.
      '';
      example = lib.literalExpression ''
        {
          go = {
            vars.language = "go";
            changes = [ "**/*.go" ];
            steps = [ { block = "setup-go"; } ];
          };
          actions.vars.language = "actions";
        }
      '';
    };

    profile = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        CI profile (top-level `profiles`) whose tools are put on `PATH`
        after the job's own steps and before `commands`, via the
        `profile-enter` step block.
      '';
      example = "renovate";
    };

    env = lib.mkOption {
      type = types.attrsOf types.str;
      default = { };
      description = ''
        Environment variables set for all backends. Merged into GitHub Actions
        job-level `env:` and GitLab CI `variables:`. Backend-specific settings
        (`github-actions.env` and `gitlab-ci.variables`) take precedence.
      '';
      example = lib.literalExpression ''
        {
          LOG_LEVEL = "debug";
          CONFIG_FILE = "config.json";
        }
      '';
    };

    artifacts = lib.mkOption {
      type = types.submodule {
        options = {
          upload = lib.mkOption {
            type = types.nullOr artifactUploadType;
            default = null;
            description = "Artifact to upload after this job completes.";
          };

          download = lib.mkOption {
            type = types.nullOr artifactDownloadType;
            default = null;
            description = "Artifact to download before this job runs.";
          };
        };
      };
      default = { };
      description = "Artifact configuration for this job.";
      example = lib.literalExpression ''
        {
          upload = { name = "build-output"; paths = [ "dist/" ]; };
          download = { name = "build-output"; };
        }
      '';
    };

    github-actions = lib.mkOption {
      type = types.submoduleWith {
        modules = [
          (
            { config, ... }:
            {
              options = {
                enable = lib.mkOption {
                  type = types.bool;
                  default = true;
                  description = "Whether the job is enabled for GitHub Actions.";
                };

                conditions = lib.mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = ''
                    Expressions joined with `&&` into the job's `if`. Pre-filled
                    from needs, change detection and triggers; add to it to
                    extend the condition, or read it to reuse another job's.
                    Each entry must stand alone, so wrap `||` in parentheses.
                  '';
                  example = [ "(github.event_name == 'push' || github.event_name == 'schedule')" ];
                };

                "if" = lib.mkOption {
                  type = types.nullOr types.str;
                  default =
                    if config.conditions == [ ] then
                      null
                    else
                      "\${{ ${lib.concatStringsSep " && " config.conditions} }}";
                  defaultText = lib.literalMD "`conditions` joined with `&&`, or `null` when empty";
                  description = "The job's `if`. Set it to replace the generated condition.";
                };
              };
              config._module.freeformType = rootConfig.types.yamlType;
            }
          )
        ];
      };
      default = { };
      description = ''
        GitHub Actions-specific job configuration. Accepts any YAML-typed
        field supported by GitHub Actions job syntax (e.g. `runs-on`,
        `environment`, `concurrency`). Merged with the shared job settings;
        backend-specific values take precedence over the shared equivalents.

        Set `enable = false` to exclude this job from GitHub Actions output
        while keeping it active for other backends.
      '';
      example = lib.literalExpression ''
        {
          runs-on = "ubuntu-latest";
          environment = "production";
          concurrency = { group = "deploy-prod"; cancel-in-progress = false; };
        }
      '';
    };

    gitlab-ci = lib.mkOption {
      type = types.submoduleWith {
        modules = [
          {
            options = {
              enable = lib.mkOption {
                type = types.bool;
                default = true;
                description = "Whether the job is enabled for GitLab CI.";
              };
            };
            config._module.freeformType = rootConfig.types.yamlType;
          }
        ];
      };
      default = { };
      description = ''
        GitLab CI-specific job configuration. Accepts any YAML-typed field
        supported by GitLab CI job syntax (e.g. `variables`, `cache`,
        `interruptible`, `resource_group`). Merged with the shared job
        settings; backend-specific values take precedence.

        Set `enable = false` to exclude this job from GitLab CI output while
        keeping it active for other backends.
      '';
      example = lib.literalExpression ''
        {
          resource_group = "deploy-prod";
          interruptible = false;
          variables.TF_VAR_env = "prod";
        }
      '';
    };

    pipelineCall = lib.mkOption {
      type = types.nullOr (
        types.submoduleWith {
          modules = [
            ./pipeline-call.nix
            { config.gitlab-ci.toChildJobName = lib.mkDefault (childJobSuffix: "${name}_${childJobSuffix}"); }
          ];
        }
      );
      default = null;
      description = ''
        Call a child pipeline instead of running commands directly.
        Generates a reusable workflow call (GitHub Actions) or a
        `trigger:include:` job (GitLab CI).

        When set, `commands` and `script` on the job are ignored.
        The child pipeline must be declared separately (e.g. a pipeline
        whose outputs are included via `gitlab-templates/<name>/template.yml`).
      '';
      example = lib.literalExpression ''
        {
          pipeline = "infra";
          inputs = { service = "api"; environment = "prod"; };
        }
      '';
    };

    process-compose = lib.mkOption {
      type = types.submoduleWith {
        modules = [
          {
            options = {
              enable = lib.mkOption {
                type = types.bool;
                default = true;
                description = "Whether the job is enabled for process-compose.";
              };

              before_script = lib.mkOption {
                type = types.listOf types.str;
                default = [ ];
                description = ''
                  Commands to run before the main `commands` in process-compose.
                  Equivalent to `gitlab-ci.before_script`; use this in
                  `jobDefaults` to set up the environment (e.g. load a Nix
                  dev shell) before every job in a job set.
                '';
                example = lib.literalExpression ''
                  [
                    "nix print-dev-env .#profile-tofu > profile-tofu.sh"
                    ". ./profile-tofu.sh"
                  ]
                '';
              };
            };
            config._module.freeformType = types.anything;
          }
        ];
      };
      default = { };
      description = ''
        process-compose-specific job configuration. Accepts arbitrary
        process-compose fields that are merged into the process definition for
        this job (e.g. `availability`, `readiness_probe`).

        Set `enable = false` to exclude this job from process-compose output
        while keeping it active for other backends.
      '';
      example = lib.literalExpression ''
        {
          availability.restart = "on_failure";
          environment = [ "DEBUG=1" ];
        }
      '';
    };
  };
}
