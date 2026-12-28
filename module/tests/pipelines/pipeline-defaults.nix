{ lib, ... }:

let
  eval =
    modules:
    (lib.evalModules {
      modules = [ ../../top-level ] ++ modules;
    }).config;
in
{
  test-pipeline-defaults-applied = {
    expr =
      let
        cfg = eval [
          {
            pipelineDefaults.github-actions.defaultRunsOn = "ubuntu-latest";
            pipelines.a = { };
            pipelines.b = { };
          }
        ];
      in
      {
        a = cfg.pipelines.a.github-actions.defaultRunsOn;
        b = cfg.pipelines.b.github-actions.defaultRunsOn;
      };
    expected = {
      a = "ubuntu-latest";
      b = "ubuntu-latest";
    };
  };

  test-pipeline-defaults-overridden = {
    expr =
      let
        cfg = eval [
          {
            pipelineDefaults.github-actions.defaultRunsOn = "ubuntu-latest";
            pipelines.a.github-actions.defaultRunsOn = lib.mkForce "macos-latest";
          }
        ];
      in
      cfg.pipelines.a.github-actions.defaultRunsOn;
    expected = "macos-latest";
  };

  test-pipeline-defaults-applied-to-child = {
    expr =
      let
        cfg = eval [
          {
            pipelineDefaults.github-actions.defaultRunsOn = "ubuntu-latest";
            pipelines.parent.pipelines.child = { };
          }
        ];
      in
      cfg.pipelines.parent.pipelines.child.github-actions.defaultRunsOn;
    expected = "ubuntu-latest";
  };

  test-pipeline-defaults-child-overridden = {
    expr =
      let
        cfg = eval [
          {
            pipelineDefaults.github-actions.defaultRunsOn = "ubuntu-latest";
            pipelines.parent.pipelines.child.github-actions.defaultRunsOn = lib.mkForce "macos-latest";
          }
        ];
      in
      cfg.pipelines.parent.pipelines.child.github-actions.defaultRunsOn;
    expected = "macos-latest";
  };

  test-action-registry-inherited = {
    expr =
      let
        cfg = eval [
          {
            actionRegistry = {
              checkout = "actions/checkout@top";
              github-script = "actions/github-script@top";
            };
            pipelines.a = { };
            pipelines.parent.pipelines.child = { };
          }
        ];
        pick = r: {
          inherit (r) checkout github-script;
          inherit (r) upload-artifact;
        };
      in
      {
        a = pick cfg.pipelines.a.github-actions.actionRegistry;
        child = pick cfg.pipelines.parent.pipelines.child.github-actions.actionRegistry;
      };
    expected =
      let
        r = {
          checkout = "actions/checkout@top";
          github-script = "actions/github-script@top";
          upload-artifact = "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9"; # v7
        };
      in
      {
        a = r;
        child = r;
      };
  };

  test-action-registry-inherited-from-parent = {
    expr =
      let
        cfg = eval [
          {
            actionRegistry.checkout = "actions/checkout@top";
            pipelines.parent = {
              github-actions.actionRegistry.checkout = "actions/checkout@parent";
              pipelines.child = { };
            };
          }
        ];
      in
      cfg.pipelines.parent.pipelines.child.github-actions.actionRegistry.checkout;
    expected = "actions/checkout@parent";
  };

  test-action-registry-top-level-has-builtins = {
    expr =
      let
        cfg = eval [ { actionRegistry.setup = "acme/setup@pinned"; } ];
      in
      cfg.actionRegistry.checkout == (import ../../default-actions.nix).checkout;
    expected = true;
  };

  test-action-registry-overridden = {
    expr =
      let
        cfg = eval [
          {
            actionRegistry.checkout = "actions/checkout@top";
            pipelineDefaults.github-actions.actionRegistry.checkout = "actions/checkout@defaults";
            pipelines.a = { };
            pipelines.b.github-actions.actionRegistry.checkout = lib.mkForce "actions/checkout@b";
          }
        ];
      in
      {
        a = cfg.pipelines.a.github-actions.actionRegistry.checkout;
        b = cfg.pipelines.b.github-actions.actionRegistry.checkout;
      };
    expected = {
      a = "actions/checkout@defaults";
      b = "actions/checkout@b";
    };
  };
}
