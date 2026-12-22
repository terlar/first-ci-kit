{
  lib,
  inputs,
  ...
}:

{
  imports = [
    inputs.dev-flake.flakeModule
    inputs.process-compose.flakeModule
    ../extra/process-compose.nix
    ./ci.nix
  ];

  systems = [
    "aarch64-darwin"
    "aarch64-linux"
    "x86_64-linux"
  ];

  dev.name = "terlar/first-ci-kit";

  flake.tests.first-ci-kit = import ../module/tests {
    inherit lib;
    ci-lib = import ../module/lib { inherit lib; };
  };

  perSystem =
    { config, pkgs, ... }:
    {
      devshells.default.commands = [ { package = pkgs.adr-tools; } ];

      pre-commit.check.enable = false;
      pre-commit.settings.hooks = {
        conform.enable = true;
        generate-module-docs = {
          enable = true;
          stages = [ "pre-push" ];

          name = "generate-module-docs";
          description = "Generate first-ci-kit module documentation.";
          entry =
            lib.pipe
              {
                name = "generate-module-docs";
                text = ''
                  out="$(nix build --extra-experimental-features 'nix-command flakes' \
                    --print-out-paths \
                    .#module-docs
                  )"

                  cp --no-preserve=all --force "$out" "module/README.md"
                '';
              }
              [
                pkgs.writeShellApplication
                lib.getExe
              ];

          files = "^module/.*\\.nix$";
        };

        first-ci-kit-profile-registry.enable = true;

        first-ci-kit-gen-github-actions = {
          enable = true;
          files = "^dev/(flake-module|ci)\\.nix$";
          settings.pipelines = {
            default = ".github/workflows/ci.yml";
            e2e = ".github/workflows/e2e.yml";
          };
        };
      };

      checks = {
        component-pipelines = import ./checks/component-pipelines.nix { inherit lib pkgs inputs; };
        gha-path-changes = pkgs.callPackage ./checks/gha-path-changes.nix { inherit config; };
        gha-job-summary = pkgs.callPackage ./checks/gha-job-summary.nix { };
        gitlab-variant-guard = pkgs.callPackage ./checks/gitlab-variant-guard.nix { inherit lib; };
        glob-to-regex = pkgs.callPackage ./checks/glob-to-regex.nix { };
        profile-scripts = pkgs.callPackage ./checks/profile-scripts.nix { };
        git-hooks = import ./checks/git-hooks.nix { inherit lib pkgs inputs; };
        step-block-actions = import ./checks/step-block-actions.nix { inherit lib pkgs inputs; };
      };

      packages.module-docs = pkgs.callPackage ../packages/module-docs {
        moduleRoot = ../module;
      };
    };
}
