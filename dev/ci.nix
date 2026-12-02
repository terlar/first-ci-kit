{ config, ... }:

let
  actions = config.first-ci-kit.actions;
in
{
  # Dogfood
  # Renovate keeps these pins current via the custom manager in .github/renovate.json.
  first-ci-kit.actions = {
    checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
    install-nix = "cachix/install-nix-action@382a9ed9481c7c1f94f68b72ef105b3417c73877"; # v32
    cachix = "cachix/cachix-action@38b082610b782e7e93e209c35fd730d399dee866"; # v17
  };

  first-ci-kit.pipelines = {
    default = {
      github-actions = {
        defaultRunsOn = "ubuntu-latest";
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
            steps = [
              {
                uses = actions.install-nix;
                "with" = {
                  extra_nix_config = ''
                    max-jobs = auto
                  '';
                };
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
          };

          commands = [
            "nix eval .#tests.first-ci-kit"
            "nix flake check"
          ];
        };
      };
    };
  };
}
