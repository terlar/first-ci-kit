{ lib, ... }:

let
  inherit (lib) types;
in
{
  options = {
    jobFactories = lib.mkOption {
      type = types.lazyAttrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              mode = lib.mkOption {
                type = types.enum [
                  "jobs"
                  "matrix"
                ];
                default = "jobs";
                description = ''
                  How `applications` are rendered. `jobs` calls `fn` once per
                  application. `matrix` renders one job with a variant per
                  application (see job `variants`): `fn` is called with
                  references for string arguments that differ between
                  applications, so it may only use them inside strings.
                  Change paths are read per application. Other differing
                  arguments must be listed in `variantArgs`. `fn` must return
                  exactly one job.
                '';
              };

              matrixJobName = lib.mkOption {
                type = types.str;
                default = name;
                defaultText = lib.literalMD "the factory name";
                description = "Name of the job rendered in `matrix` mode.";
              };

              variantArgs.name = lib.mkOption {
                type = types.nullOr types.str;
                default = null;
                description = ''
                  Name of the `fn` argument whose value names each variant in
                  `matrix` mode. `null` joins all differing string arguments
                  with `-`.
                '';
                example = "language";
              };

              variantArgs.steps = lib.mkOption {
                type = types.nullOr types.str;
                default = null;
                description = ''
                  Name of the `fn` argument holding steps specific to one
                  application. In `matrix` mode `fn` gets `[ ]` for it and the
                  steps become that variant's `steps`.
                '';
                example = "steps";
              };

              fn = lib.mkOption {
                type = types.functionTo types.attrs;
                description = ''
                  Factory function that receives a context attrset and returns
                  pipeline-level config (typically `{ jobs = { … }; jobSets = { … }; }`).

                  When used via `config.stacks`, the context contains:
                  `{ stack, component, deployment, needs, formatJobName, factoryName }`.
                  When used via `applications`, the context is whatever attrset was
                  passed in that list entry.
                '';
                example = lib.literalExpression ''
                  { stack, component, deployment, needs, formatJobName, ... }:
                  let
                    jobName = formatJobName [ stack.name component.name deployment ];
                  in
                  {
                    jobs.''${jobName} = {
                      image = "registry.example.com/tofu:latest";
                      needs = map (n: n.jobSet) needs;
                      script = [ "tofu -chdir=stacks/''${stack.name}/''${component.name} apply" ];
                    };
                    jobSets.''${jobName}.jobs = [ jobName ];
                  }
                '';
              };

              applications = lib.mkOption {
                type = types.listOf types.attrs;
                default = [ ];
                description = ''
                  List of argument attrsets to apply to `fn`. Each entry calls
                  `fn <args>` and merges the result into the pipeline config.

                  Typically populated automatically by the stacks engine; set
                  manually only when using a factory without the stacks module.
                '';
                example = lib.literalExpression ''
                  [
                    { stack = "networking"; component = "vpc"; deployment = "prod"; needs = []; }
                    { stack = "networking"; component = "dns"; deployment = "prod"; needs = []; }
                  ]
                '';
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Named job factories. Each factory has a `fn` that produces pipeline
        config from an argument attrset, and an `applications` list of argument
        attrsets to apply.

        Factories are referenced by name from `config.stacks.*.jobFactory` or
        `config.defaultJobFactory`.
      '';
      example = lib.literalExpression ''
        {
          tofu-component.fn = { stack, component, deployment, formatJobName, needs, ... }:
            let jobName = formatJobName [ stack.name component.name deployment ]; in
            {
              jobs.''${jobName} = {
                image = "registry.example.com/tofu:1.9";
                script = [ "tofu apply" ];
              };
              jobSets.''${jobName}.jobs = [ jobName ];
            };
        }
      '';
    };
  };
}
