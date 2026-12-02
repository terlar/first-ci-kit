{ lib, ... }:

let
  eval =
    modules:
    (lib.evalModules {
      modules = [ ../../top-level ] ++ modules;
    }).config;
in
{
  test-actions-pipeline-module-arg = {
    expr =
      let
        cfg = eval [
          {
            actions.checkout = "actions/checkout@test";
            pipelines.p = { actions, ... }: {
              jobs.j.github-actions.custom = actions.checkout;
            };
          }
        ];
      in
      cfg.pipelines.p.github-actions.settings.jobs.j.custom;
    expected = "actions/checkout@test";
  };

  test-actions-child-pipeline-module-arg = {
    expr =
      let
        cfg = eval [
          {
            actions.checkout = "actions/checkout@test";
            pipelines.parent.pipelines.child = { actions, ... }: {
              jobs.j.github-actions.custom = actions.checkout;
            };
          }
        ];
      in
      cfg.pipelines.parent.pipelines.child.github-actions.settings.jobs.j.custom;
    expected = "actions/checkout@test";
  };

  test-actions-step-block-expanded = {
    expr =
      let
        cfg = eval [
          (
            { config, ... }:
            let
              inherit (config) actions;
            in
            {
              actions.install-nix = "cachix/install-nix-action@test";
              stepBlocks.nix-setup.steps = _: [
                { github-actions.uses = actions.install-nix; }
              ];
              pipelines.p.jobs.j = {
                checkout.enable = false;
                steps = [ { block = "nix-setup"; } ];
              };
            }
          )
        ];
      in
      cfg.pipelines.p.github-actions.settings.jobs.j.steps;
    expected = [
      { uses = "cachix/install-nix-action@test"; }
    ];
  };

  test-actions-step-block-native = {
    expr =
      let
        cfg = eval [
          (
            { config, ... }:
            let
              inherit (config) actions;
            in
            {
              actions.install-nix = "cachix/install-nix-action@test";
              stepBlocks.nix-setup.steps = _: [
                { github-actions.uses = actions.install-nix; }
              ];
              pipelines.p = {
                github-actions.stepBlocks.mode = "native";
                jobs.j.steps = [ { block = "nix-setup"; } ];
              };
            }
          )
        ];
      in
      cfg.pipelines.p.github-actions.actions.nix-setup;
    expected = {
      name = "nix-setup";
      inputs = { };
      runs = {
        using = "composite";
        steps = [
          { uses = "cachix/install-nix-action@test"; }
        ];
      };
    };
  };
}
