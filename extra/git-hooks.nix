{
  config,
  lib,
  flake-parts-lib,
  ...
}:

let
  inherit (lib) types;
  inherit (config.first-ci-kit) profileRegistry;

  nixFiles = "(\\.nix$|(^|/)flake\\.lock$)";

  # Plain builtins: no lib inside `nix eval --apply`.
  profileOutPaths = ''
    ps:
    builtins.mapAttrs (_: p: p.outPath) (
      removeAttrs ps (builtins.filter (n: builtins.substring 0 8 n != "profile-") (builtins.attrNames ps))
    )
  '';

  extendHooks =
    {
      config,
      hookModule,
      pkgs,
      ...
    }:
    let
      mkHook =
        {
          name,
          description,
          package,
        }:
        {
          inherit name description package;
          entry = lib.getExe package;
          files = lib.mkDefault nixFiles;
          pass_filenames = false;
        };

      # Build a shell script that evaluates all pipelines in one nix build call
      # by referencing the bundle derivation, then copies each file to its destination.
      writePipelineGenerator =
        {
          backend,
          pipelines,
          actions ? { },
        }:
        pkgs.writeShellApplication {
          name = "generate-${backend}";
          runtimeInputs = [ pkgs.yq-go ];
          text =
            let
              copy = src: outputPath: ''
                mkdir -p "$(dirname ${lib.escapeShellArg outputPath})"
                yq --prettyPrint --output-format yaml "$bundle"/${lib.escapeShellArg src} > ${lib.escapeShellArg outputPath}
              '';
              copyPipeline = name: copy "${name}.yml";
              copyAction = name: copy "actions/${name}/action.yml";
            in
            ''
              bundle="$(nix build --extra-experimental-features 'nix-command flakes' \
                --print-out-paths \
                .#ci-pipelines-${backend}
              )"
            ''
            + lib.concatStrings (lib.mapAttrsToList copyPipeline pipelines)
            + lib.concatStrings (lib.mapAttrsToList copyAction actions);
        };
    in
    {
      options.hooks = {
        first-ci-kit-gen-github-actions = lib.mkOption {
          description = "generate GitHub Actions workflow";
          type = types.submodule {
            imports = [ hookModule ];
            options.settings = {
              pipelines = lib.mkOption {
                type = types.attrsOf types.str;
                default = {
                  default = ".github/workflows/ci.yml";
                };
                description = "Pipeline name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    default = ".github/workflows/ci.yml";
                    nightly = ".github/workflows/nightly.yaml";
                  }
                '';
              };
              actions = lib.mkOption {
                type = types.attrsOf types.str;
                default = { };
                description = "Action name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    greet = ".github/actions/greet/action.yml";
                  }
                '';
              };
            };
          };
        };

        first-ci-kit-gen-gitlab-ci = lib.mkOption {
          description = "generate GitLab CI pipeline";
          type = types.submodule {
            imports = [ hookModule ];
            options.settings = {
              pipelines = lib.mkOption {
                type = types.attrsOf types.str;
                default = {
                  default = ".gitlab-ci.yml";
                };
                description = "Pipeline name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    default = ".gitlab-ci.yml";
                    pr = ".gitlab/ci-pr.yml";
                  }
                '';
              };
            };
          };
        };
      };

      config.hooks = {
        first-ci-kit-gen-github-actions = mkHook {
          name = "generate-github-actions";
          description = "generate GitHub Actions workflow";
          package = writePipelineGenerator {
            backend = "github-actions";
            inherit (config.hooks.first-ci-kit-gen-github-actions.settings) pipelines actions;
          };
        };

        first-ci-kit-gen-gitlab-ci = mkHook {
          name = "generate-gitlab-ci";
          description = "generate GitLab CI pipeline";
          package = writePipelineGenerator {
            backend = "gitlab-ci";
            inherit (config.hooks.first-ci-kit-gen-gitlab-ci.settings) pipelines;
          };
        };

        first-ci-kit-profile-registry = mkHook {
          name = "profile-registry";
          description = "record CI profile store paths";
          package = pkgs.writeShellApplication {
            name = "profile-registry";
            runtimeInputs = [ pkgs.yq-go ];
            text = ''
              out=${lib.escapeShellArg profileRegistry.file}
              tmp="$(mktemp "$out.XXXXXX")"
              trap 'rm -f "$tmp"' EXIT
              nix eval --extra-experimental-features 'nix-command flakes' --json \
                .#packages.${profileRegistry.system} \
                --apply ${lib.escapeShellArg profileOutPaths} \
                | yq --input-format json --output-format json > "$tmp"
              mv "$tmp" "$out"
            '';
          };
        };
      };
    };
in
{
  options = {
    first-ci-kit = lib.mkOption {
      type = types.submoduleWith {
        modules = [
          {
            options.autoConfigureHooks = lib.mkOption {
              type = types.bool;
              default = true;
              description = ''
                When enabled, automatically populate `settings.pipelines` on the
                `first-ci-kit-gen-github-actions` and `first-ci-kit-gen-gitlab-ci`
                pre-commit hooks from `first-ci-kit.pipelines`, following the
                name-based path convention.  Set to `false` to manage hook pipeline
                mappings manually.
              '';
            };
          }
        ];
      };
    };

    perSystem = flake-parts-lib.mkPerSystemOption {
      options.pre-commit.settings = lib.mkOption {
        type = types.submoduleWith { modules = [ extendHooks ]; };
      };
    };
  };

  config = lib.mkMerge [
    {
      # Lazy pre-commit hooks for CI profiles: a profile carries
      # pre-commit-config-lazy, and each hook fetches its closure on first run.
      perSystem =
        { config, pkgs, ... }:
        let
          enabledHooks = lib.filterAttrs (_: hook: hook.enable) config.pre-commit.settings.hooks;

          # Keyed by hook.id (may differ from the attr name), matching rawConfig.
          hookPackages = lib.mapAttrs' (
            _: hook:
            lib.nameValuePair "pre-commit-hook-${hook.id}" (
              pkgs.writeShellScript "pre-commit-hook-${hook.id}" ''exec ${hook.entry} "$@"''
            )
          ) enabledHooks;

          lazyHook = pkgs.writeShellApplication {
            name = "pre-commit-lazy-hook";
            # nix and nix-store come from the host (CI runner).
            runtimeInputs = [ pkgs.flock ];
            text = ''
              id="$1" path="$2"
              shift 2
              if ! nix-store --realise "$path" >/dev/null 2>&1; then
                # Hooks run in parallel: build all closures once, under a lock.
                exec 9>"''${TMPDIR:-/tmp}/pre-commit-hook-closures.lock"
                flock 9
                if ! nix-store --realise "$path" >/dev/null 2>&1; then
                  echo "pre-commit-hook-$id not in nix cache, building hook closures from flake" >&2
                  nix build --extra-experimental-features 'nix-command flakes' --no-link .#pre-commit-hook-closures
                fi
                flock -u 9
              fi
              exec "$path" "$@"
            '';
          };

          inherit (config.pre-commit.settings) rawConfig;
          lazyEntry =
            hook:
            hook
            // {
              # Context discarded so the config does not pull every hook closure.
              entry = "${lib.getExe lazyHook} ${hook.id} ${
                builtins.unsafeDiscardStringContext hookPackages."pre-commit-hook-${hook.id}".outPath
              }";
            };
        in
        {
          legacyPackages = hookPackages // {
            pre-commit-hook-closures = pkgs.linkFarm "pre-commit-hook-closures" (
              lib.mapAttrs' (name: lib.nameValuePair "bin/${name}") hookPackages
            );
            pre-commit-config-lazy = (pkgs.formats.json { }).generate "pre-commit-config-lazy.json" (
              rawConfig
              // {
                repos = map (repo: repo // { hooks = map lazyEntry repo.hooks; }) rawConfig.repos;
              }
            );
          };
        };
    }

    (lib.mkIf config.first-ci-kit.autoConfigureHooks (
      let
        ghPipelines = lib.filterAttrs (
          _: pipeline: pipeline.github-actions.generate
        ) config.first-ci-kit.pipelines;
      in
      {
        # Auto-populate settings.pipelines for the pre-commit hooks from pipeline
        # definitions.  The default pipeline uses well-known root output paths;
        # all other pipelines follow the name-based convention so they require no
        # manual hook configuration.
        perSystem.pre-commit.settings.hooks = {
          first-ci-kit-gen-github-actions.settings.pipelines = lib.pipe ghPipelines [
            (lib.mapAttrs (
              name: _: lib.mkDefault ".github/workflows/${if name == "default" then "ci" else name}.yml"
            ))
          ];

          first-ci-kit-gen-github-actions.settings.actions = lib.pipe ghPipelines [
            lib.attrValues
            (lib.concatMap (p: [ p ] ++ lib.attrValues p.pipelines))
            (map (p: p.github-actions.actions))
            lib.mergeAttrsList
            (lib.mapAttrs (n: _: lib.mkDefault ".github/actions/${n}/action.yml"))
          ];

          first-ci-kit-gen-gitlab-ci.settings.pipelines = lib.pipe config.first-ci-kit.pipelines [
            (lib.filterAttrs (_: pipeline: pipeline.gitlab-ci.generate))
            (lib.mapAttrs (
              name: pipeline:
              lib.mkDefault (if name == "default" then ".gitlab-ci.yml" else pipeline.gitlab-ci.templatePath)
            ))
          ];
        };
      }
    ))
  ];
}
