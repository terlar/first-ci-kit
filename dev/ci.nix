_:

let
  pushToken = "\${{ secrets.CACHIX_AUTH_TOKEN }}";
in
{
  # Dogfood
  first-ci-kit = {
    profiles.e2e.packages = ps: [
      ps.glab
      ps.pipeline-graph
    ];

    pipelineDefaults =
      { config, ... }:
      let
        actions = config.github-actions.actionRegistry;
      in
      {
        # Renovate keeps these pins current via the custom manager in .github/renovate.json.
        github-actions.actionRegistry = {
          install-nix = "cachix/install-nix-action@f0447bf06aa65bf41cbcb8dc59be1676534b620c"; # v32
          cachix = "cachix/cachix-action@982fc1dcbd6f7b2fc2fffb14df5755bd482f4a1d"; # v18
        };

        stepBlocks.nix = {
          description = "Install Nix with the terlar binary cache";
          # Composite actions cannot read secrets, so callers pass the token.
          inputs.authToken = {
            description = "Cachix auth token; empty for read-only";
            default = "";
          };
          steps =
            { inputs }:
            [
              {
                github-actions = {
                  uses = actions.install-nix;
                  "with".extra_nix_config = ''
                    max-jobs = auto
                  '';
                };
              }
              {
                github-actions = {
                  uses = actions.cachix;
                  "with" = {
                    useDaemon = true;
                    name = "terlar";
                    inherit (inputs) authToken;
                  };
                };
              }
            ];
        };
      };

    profileCache = {
      url = "https://terlar.cachix.org";
      warmup = {
        enable = true;
        job = {
          steps = [
            {
              block = "nix";
              inputs.authToken = pushToken;
            }
          ];
          branches.main.triggers.onPush = true;
        };
      };
    };

    pipelines = {
      default = {
        github-actions = {
          defaultRunsOn = "ubuntu-latest";
          stepBlocks.mode = "native";
          changes.mode = "native";
          settings = {
            name = "CI";
            on.push = {
              branches = [ "main" ];
            };
            on.pull_request = {
              branches = [ "main" ];
            };
          };
        };

        process-compose.cli.environment.PC_DISABLE_TUI = true;

        jobs = {
          check = {
            steps = [
              {
                block = "nix";
                inputs.authToken = pushToken;
              }
            ];

            commands = [
              "nix eval .#tests.first-ci-kit"
              "nix flake check"
            ];
          };
        };
      };
      e2e = {
        github-actions = {
          defaultRunsOn = "ubuntu-latest";
          stepBlocks.mode = "native";
          changes.mode = "native";
          settings = {
            name = "e2e";
            on = {
              pull_request = {
                branches = [ "main" ];
                types = [
                  "opened"
                  "synchronize"
                  "reopened"
                  "labeled"
                ];
                paths = [
                  "module/**"
                  "packages/**"
                  "extra/**"
                  "flake.nix"
                  "flake-module.nix"
                  "e2e/**"
                  ".github/workflows/e2e.yml"
                ];
              };
              workflow_dispatch.inputs.platform = {
                description = "Platforms to test";
                type = "choice";
                options = [
                  "github"
                  "gitlab"
                  "both"
                ];
                default = "both";
              };
            };
            # The sandbox repos are shared, so only one run at a time.
            concurrency = {
              group = "e2e";
              cancel-in-progress = false;
            };
          };
        };

        jobs.e2e = {
          profile = "e2e";
          steps = [ { block = "nix"; } ];
          github-actions = {
            name = "e2e (\${{ matrix.platform }})";
            # Fork PRs get no secrets. Adding any other label must not start a run.
            "if" =
              "github.event_name != 'pull_request' || (github.event.pull_request.head.repo.full_name == github.repository && (github.event.action != 'labeled' || github.event.label.name == 'e2e-gitlab'))";
            environment = "e2e";
            timeout-minutes = 60;
            strategy = {
              fail-fast = false;
              # GitLab has a CI minutes quota: on PRs it only runs with the e2e-gitlab label.
              matrix.platform = "\${{ fromJSON(github.event_name == 'workflow_dispatch' && (inputs.platform == 'both' && '[\"github\",\"gitlab\"]' || format('[\"{0}\"]', inputs.platform)) || contains(github.event.pull_request.labels.*.name, 'e2e-gitlab') && '[\"github\",\"gitlab\"]' || '[\"github\"]') }}";
            };
            env = {
              SANDBOX_GITHUB = "terlar/first-ci-kit-e2e";
              SANDBOX_GITLAB = "terlar/first-ci-kit-e2e";
              E2E_GITLAB_TOKEN = "\${{ secrets.E2E_GITLAB_TOKEN }}";
              E2E_GITHUB_TOKEN = "\${{ secrets.E2E_GITHUB_TOKEN }}";
            };
          };

          commands = [
            "e2e/selftest.sh"
            "e2e/run.sh all \${{ matrix.platform }}"
          ];
        };
      };
    };
  };
}
