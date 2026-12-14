let
  # Renovate keeps these pins current via the custom manager in .github/renovate.json.
  actions = {
    checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
    install-nix = "cachix/install-nix-action@f0447bf06aa65bf41cbcb8dc59be1676534b620c"; # v32
    cachix = "cachix/cachix-action@982fc1dcbd6f7b2fc2fffb14df5755bd482f4a1d"; # v18
  };
in
{
  # Dogfood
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
