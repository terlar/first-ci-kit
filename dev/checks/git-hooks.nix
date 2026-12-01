{
  pkgs,
  lib,
  inputs,
}:

let
  # Evaluated in isolation so the fixture pipeline is not generated into this repo.
  evalPerSystem =
    extraModule:
    (inputs.flake-parts.lib.evalFlakeModule { inputs.self = { }; } {
      systems = [ pkgs.stdenv.hostPlatform.system ];
      imports = [
        extraModule
        inputs.dev-flake.inputs.git-hooks.flakeModule
        ../../flake-module.nix
        ../../extra/git-hooks
      ];
      perSystem._module.args.pkgs = pkgs;
      first-ci-kit.pipelines = {
        default.jobs.check.commands = [ "true" ];
        github-actions-only = {
          gitlab-ci.generate = false;
          github-actions.stepBlocks.mode = "native";
          stepBlocks.greet.steps = _: [ { run = "echo hello"; } ];
          jobs.greet = {
            checkout.enable = true;
            steps = [ { block = "greet"; } ];
          };
        };
      };
    }).config.allSystems.${pkgs.stdenv.hostPlatform.system};
  perSystem = evalPerSystem { };
  duplicateIds = evalPerSystem {
    perSystem.pre-commit.settings.hooks = lib.genAttrs [ "a" "b" ] (_: {
      enable = true;
      id = "same";
      entry = "true";
    });
  };
  inherit (perSystem.pre-commit.settings) hooks;
  ghEnabled =
    (evalPerSystem {
      perSystem.pre-commit.settings.hooks.first-ci-kit-gen-github-actions.enable = true;
    }).pre-commit.settings.hooks;
  gh = hooks.first-ci-kit-gen-github-actions;
  gl = hooks.first-ci-kit-gen-gitlab-ci;

  tests = {
    "github-actions: default pipelines" = gh.settings.pipelines.default == ".github/workflows/ci.yml";
    "gitlab-ci: default pipelines" = gl.settings.pipelines.default == ".gitlab-ci.yml";
    "github-actions: hook name" = gh.name == "generate-github-actions";
    "gitlab-ci: hook name" = gl.name == "generate-gitlab-ci";
    "github-actions: pass_filenames is false" = !gh.pass_filenames;
    "gitlab-ci: pass_filenames is false" = !gl.pass_filenames;

    # autoConfigureHooks filtering: pipeline with gitlab-ci.generate = false
    # should be excluded from gitlab-ci hook but included in github-actions hook
    "autoConfigureHooks: gitlab-ci excludes pipeline with generate = false" =
      !(gl.settings.pipelines ? "github-actions-only");
    "autoConfigureHooks: github-actions includes pipeline with gitlab-ci.generate = false" =
      gh.settings.pipelines ? "github-actions-only";

    "github-actions: actions auto-configured" =
      gh.settings.actions.greet == ".github/actions/greet/action.yml";

    "profile-registry: hook name" = hooks.first-ci-kit-profile-registry.name == "profile-registry";
    "actionlint: disabled without github-actions hook" = !hooks.actionlint.enable;
    "actionlint: enabled with github-actions hook" = ghEnabled.actionlint.enable;
    "lazy hooks: closures package" = perSystem.legacyPackages ? pre-commit-hook-closures;
    "lazy hooks: config package" = perSystem.legacyPackages ? pre-commit-config-lazy;
    "lazy hooks: duplicate ids throw" =
      !(builtins.tryEval duplicateIds.legacyPackages.pre-commit-hook-closures.drvPath).success;
  };
in
pkgs.runCommand "test-git-hooks" { } (
  ''
    set -e
  ''
  + lib.concatStrings (
    lib.mapAttrsToList (
      name: check:
      if check then
        ""
      else
        ''
          echo "FAILED: ${name}"
          exit 1
        ''
    ) tests
  )
  + ''
    echo "All git-hooks tests passed" > $out
  ''
)
