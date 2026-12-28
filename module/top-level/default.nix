{ lib, config, ... }:

let
  topConfig = config;
  ci-lib = import ../lib { inherit lib; };
in
{
  imports = [
    ./interface.nix
    ./profiles
  ];

  options.pipelines = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submoduleWith {
        modules = [ topConfig.pipelineModule ];
      }
    );
  };

  config = {
    actionRegistry = lib.mapAttrs (_: lib.mkDefault) (import ../default-actions.nix);

    pipelineModule =
      { name, config, ... }:
      {
        imports = [
          ../.
          topConfig.pipelineDefaults
        ];
        _module.args = {
          # Outside `pipelines` there is no attribute name. 1600 is weaker than the
          # mkOptionDefault (1500) submodules set it at, so the real name wins.
          name = lib.mkOverride 1600 "<name>";
          # Make all top-level pipelines accessible to the job renderer so that
          # pipelineCall can resolve templatePath for sibling (non-child) pipelines.
          allPipelines = topConfig.pipelines;
          # Profiles are top-level; pipeline modules need them for e.g. jobSets per profile.
          inherit (topConfig) profiles;
        };
        # Child pipelines are separate evaluations, so pass the defaults down
        # explicitly. Without this, `pipelineDefaults` only reaches top-level
        # pipelines and child workflows silently use the built-in defaults.
        childPipelineDefaults = topConfig.pipelineDefaults;
        # Default templatePath follows the convention
        # "<templatesPath>/<name>/template.yml" so that pipelines used as
        # GitLab CI components require no explicit path configuration.
        gitlab-ci.templatePath = lib.mkDefault "${config.gitlab-ci.templatesPath}/${name}/template.yml";
        stepBlocks = lib.mapAttrs (_: lib.mkDefault) topConfig.stepBlocks;
        github-actions.actionRegistry = lib.mapAttrs (_: lib.mkDefault) topConfig.actionRegistry;
      };

    pipelines = lib.mkMerge (
      lib.mapAttrsToList (
        prefix: cp:
        let
          sd = cp.stackDiscovery;
        in
        if (sd.stackName or null) == null then
          throw "first-ci-kit.componentPipelines.${prefix}: stackDiscovery.stackName must be set"
        else
          lib.listToAttrs (
            map (
              c:
              lib.nameValuePair (cp.name c) (_: {
                imports = [
                  cp.module
                ];
                _module.args.component = c;
                stackDiscovery = {
                  enable = true;
                  includeComponents = [ c ];
                }
                // sd;
              })
            ) (ci-lib.discoverComponentNames sd)
          )
      ) config.componentPipelines
    );
  };
}
