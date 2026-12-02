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
}
