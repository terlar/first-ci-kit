{
  lib,
  pkgs,
  inputs,
}:

let
  evalPipelines' =
    defaults: module:
    (inputs.flake-parts.lib.evalFlakeModule { inputs.self = { }; } {
      systems = [ ];
      imports = [ ../../flake-module.nix ];
      first-ci-kit.pipelineDefaults = defaults;
      first-ci-kit.componentPipelines.service = {
        module = {
          imports = [ module ];
          defaultJobFactory = "noop";
          jobFactories.noop.fn = _: { };
        };
        stackDiscovery = {
          path = ../../module/tests/stacks/fixtures/services;
          stackName = "services";
          deployments.subdirectory = "config";
        };
      };
    }).config.first-ci-kit.pipelines;

  evalPipelines = evalPipelines' { };

  # Module args must be unique, so importing pipelineDefaults twice fails.
  withDefaultsArg = evalPipelines' { _module.args.fromDefaults = "d"; } (
    { fromDefaults, ... }:
    {
      github-actions.settings.name = fromDefaults;
    }
  );

  pipelines = evalPipelines { github-actions.settings.name = "x"; };
  withComponentArg = evalPipelines (
    { component, ... }:
    {
      github-actions.settings.name = component;
    }
  );

  checks = [
    (lib.assertMsg (
      lib.attrNames pipelines == [
        "service-a"
        "service-b"
      ]
    ) "pipelines: ${toString (lib.attrNames pipelines)}")
    (lib.assertMsg (
      lib.attrNames pipelines.service-a.stacks.services.components == [ "a" ]
    ) "service-a components")
    (lib.assertMsg (pipelines.service-a.github-actions.settings.name == "x") "module imported")
    (lib.assertMsg (
      withComponentArg.service-b.github-actions.settings.name == "b"
    ) "component module arg")
    (lib.assertMsg (
      withDefaultsArg.service-a.github-actions.settings.name == "d"
    ) "pipelineDefaults imported once")
  ];
in
assert lib.all lib.id checks;
pkgs.runCommand "test-component-pipelines" { } "touch $out"
