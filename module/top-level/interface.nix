{ lib, ... }:

let
  inherit (lib) types;
  ci-lib = import ../lib { inherit lib; };
in
{
  options = {
    actions = lib.mkOption {
      type = types.lazyAttrsOf types.str;
      default = { };
      description = ''
        Named GitHub Actions references. Define them once here and use a
        `let actions = config.first-ci-kit.actions;` binding from step blocks
        and jobs instead of repeating pins.

        Pins are repository-wide. They are also passed to pipeline modules as
        the `actions` module argument, so component pipeline modules can use
        them without access to the top-level flake config.

        The registry does not resolve `uses` values implicitly; reference an
        entry explicitly, e.g. `uses = actions.install-nix`.
      '';
      example = lib.literalExpression ''
        {
          checkout = "actions/checkout@<sha>"; # v7
          install-nix = "cachix/install-nix-action@<sha>"; # v32
        }
      '';
    };

    stepBlocks = lib.mkOption {
      type = types.attrsOf ci-lib.types.stepBlockType;
      default = { };
      description = ''
        Named, reusable groups of backend-neutral steps with declared inputs.
        Every top-level pipeline inherits these entries (overridable per pipeline).
      '';
    };

    pipelineDefaults = lib.mkOption {
      type = types.deferredModule;
      default = { };
      description = ''
        Module merged into every top-level pipeline and its child pipelines.
        Use for shared settings such as `github-actions.defaultRunsOn` or
        `github-actions.checkoutAction`.

        Values are merged as normal module definitions. If a pipeline sets the
        same option at normal priority, use `lib.mkForce` in the pipeline or
        `lib.mkDefault` in `pipelineDefaults`.
      '';
      example = lib.literalExpression ''
        {
          github-actions = {
            defaultRunsOn = "ubuntu-latest";
            checkoutAction = "actions/checkout@<sha>"; # vX
            stepBlocks.mode = "native";
          };
        }
      '';
    };
    pipelineModule = lib.mkOption {
      type = types.deferredModule;
      readOnly = true;
      description = ''
        Module that makes up every top-level pipeline: the per-pipeline
        options, `pipelineDefaults`, the `stepBlocks`, and the `actions`,
        `allPipelines`, and `profiles` module arguments. Import it to evaluate
        a pipeline module on its own, e.g. in tests, with the same context it
        gets under `pipelines`.

        The option is read-only: extend it by importing it next to your own
        modules, not by setting it. Outside `pipelines` the `name` module
        argument defaults to `"<name>"`; set `_module.args.name` when anything
        depends on it, such as `gitlab-ci.templatePath`.
      '';
      example = lib.literalExpression ''
        (lib.evalModules {
          modules = [
            config.first-ci-kit.pipelineModule
            ./my-pipeline.nix
          ];
        }).config
      '';
    };
    pipelines = lib.mkOption {
      # Element modules are added in ./default.nix; declaring the type without
      # them here lets the docs evaluate this interface without the whole
      # pipeline option tree.
      type = types.lazyAttrsOf (types.submoduleWith { modules = [ ]; });
      default = { };
      description = ''
        Top-level pipelines. Each entry accepts every per-pipeline option and
        renders to its own CI file (e.g. `.github/workflows/<name>.yml`).
      '';
    };
    componentPipelines = lib.mkOption {
      type = types.lazyAttrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              module = lib.mkOption {
                type = types.deferredModule;
                default = { };
                description = ''
                  Pipeline module imported into every generated pipeline. The
                  component name is available as the `component` module argument.
                '';
              };
              stackDiscovery = lib.mkOption {
                type = types.attrs;
                description = ''
                  `stackDiscovery` settings used both to list components and in
                  each generated pipeline. `stackName` must be set.
                '';
              };
              name = lib.mkOption {
                type = types.functionTo types.str;
                default = component: "${name}-${component}";
                defaultText = lib.literalExpression ''component: "''${prefix}-''${component}"'';
                description = "Pipeline name for a component.";
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Fan out one top-level pipeline per component found by stack discovery.
        Each pipeline has `stackDiscovery.includeComponents = [ component ]`.
      '';
    };
  };
}
