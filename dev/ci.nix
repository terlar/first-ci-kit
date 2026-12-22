{ lib, ... }:

let
  # Renovate keeps these pins current via the custom manager in .github/renovate.json.
  actions = {
    checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
    install-nix = "cachix/install-nix-action@f0447bf06aa65bf41cbcb8dc59be1676534b620c"; # v32
    cachix = "cachix/cachix-action@982fc1dcbd6f7b2fc2fffb14df5755bd482f4a1d"; # v18
  };

  # Nix with the terlar binary cache, writable for jobs that push to it.
  cachixSteps = [
    {
      uses = actions.install-nix;
      "with".extra_nix_config = ''
        max-jobs = auto
      '';
    }
    {
      uses = actions.cachix;
      "with" = {
        useDaemon = true;
        name = "terlar";
        authToken = "\${{ secrets.CACHIX_AUTH_TOKEN }}";
      };
    }
  ];
in
{
  # Dogfood
  first-ci-kit = {
    profiles.e2e.packages = ps: [ ps.glab ];

    profileCache = {
      url = "https://terlar.cachix.org";
      warmup = {
        enable = true;
        job = {
          github-actions.steps = lib.mkOrder 900 cachixSteps;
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
          checkoutAction = actions.checkout;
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
            github-actions = {
              steps = cachixSteps;
            };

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
          checkoutAction = actions.checkout;
          settings = {
            name = "e2e";
            on = {
              pull_request = {
                branches = [ "main" ];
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
              workflow_dispatch = { };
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
          github-actions.steps = lib.mkOrder 900 [
            { uses = actions.install-nix; }
            {
              uses = actions.cachix;
              "with".name = "terlar";
            }
          ];
          github-actions = {
            name = "e2e (\${{ matrix.platform }})";
            # Fork PRs get no secrets.
            "if" =
              "github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository";
            environment = "e2e";
            timeout-minutes = 60;
            strategy = {
              fail-fast = false;
              matrix.platform = [
                "github"
                "gitlab"
              ];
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
