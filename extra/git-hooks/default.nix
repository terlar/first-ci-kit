{ config, lib, ... }:

{
  imports = [
    ./hooks.nix
    ./lazy-hooks.nix
  ];

  options.first-ci-kit = lib.mkOption {
    type = lib.types.submoduleWith {
      modules = [
        {
          options.autoConfigureHooks = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = ''
              When enabled, automatically populate `settings.pipelines` on the
              `first-ci-kit-gen-github-actions` and `first-ci-kit-gen-gitlab-ci`
              pre-commit hooks from `first-ci-kit.pipelines`, following the
              name-based path convention.  Set to `false` to manage hook pipeline
              mappings manually.
            '';
          };
        }
      ];
    };
  };

  config = lib.mkIf config.first-ci-kit.autoConfigureHooks (
    let
      ghPipelines = lib.filterAttrs (
        _: pipeline: pipeline.github-actions.generate
      ) config.first-ci-kit.pipelines;
    in
    {
      # Auto-populate settings.pipelines for the pre-commit hooks from pipeline
      # definitions.  The default pipeline uses well-known root output paths;
      # all other pipelines follow the name-based convention so they require no
      # manual hook configuration.
      perSystem.pre-commit.settings.hooks = {
        first-ci-kit-gen-github-actions.settings.pipelines = lib.pipe ghPipelines [
          (lib.mapAttrs (
            name: _: lib.mkDefault ".github/workflows/${if name == "default" then "ci" else name}.yml"
          ))
        ];

        first-ci-kit-gen-github-actions.settings.actions = lib.pipe ghPipelines [
          lib.attrValues
          (lib.concatMap (p: [ p ] ++ lib.attrValues p.pipelines))
          (map (p: p.github-actions.compositeActions))
          lib.mergeAttrsList
          (lib.mapAttrs (n: _: lib.mkDefault ".github/actions/${n}/action.yml"))
        ];

        first-ci-kit-gen-gitlab-ci.settings.pipelines = lib.pipe config.first-ci-kit.pipelines [
          (lib.filterAttrs (_: pipeline: pipeline.gitlab-ci.generate))
          (lib.mapAttrs (
            name: pipeline:
            lib.mkDefault (if name == "default" then ".gitlab-ci.yml" else pipeline.gitlab-ci.templatePath)
          ))
        ];
      };
    }
  );
}
