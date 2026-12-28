{ config, lib, ... }:

let
  cfg = config.first-ci-kit;
in
{
  options.first-ci-kit = lib.mkOption {
    type = lib.types.submoduleWith { modules = [ ./module/top-level ]; };
    default = { };
    description = "first-ci-kit configuration.";
  };

  config.perSystem =
    { config, pkgs, ... }:
    let
      # Collect top-level pipeline files for a given backend getter.
      # Returns a list of { name = "<key>.yml"; path = <drv>; } suitable for linkFarm.
      # Child pipelines are intentionally excluded: they are dispatch targets built
      # on-demand in CI via mkGitlabDispatchJobs, not generated locally.
      allPipelineFiles =
        getter:
        lib.mapAttrsToList (name: value: {
          name = "${name}.yml";
          path = getter value;
        }) cfg.pipelines;

      # Top-level pipelines (with their children) that generate GitHub Actions.
      githubActionsPipelines = lib.pipe cfg.pipelines [
        (lib.filterAttrs (_: p: p.github-actions.generate))
        lib.attrValues
        (lib.concatMap (p: [ p ] ++ lib.attrValues p.pipelines))
      ];

      # Union of github-actions.actionFiles over every generated top-level
      # pipeline and its children, keyed by action name. Files are
      # content-addressed, so a differing path means differing content.
      actionFiles = lib.pipe githubActionsPipelines [
        (map (p: p.github-actions.actionFiles))
        (lib.zipAttrsWith (
          name: paths:
          lib.throwIf (
            lib.length (lib.unique paths) > 1
          ) "first-ci-kit: action ${name} differs between pipelines" (lib.head paths)
        ))
        (lib.mapAttrsToList (
          name: path: {
            name = "actions/${name}/action.yml";
            inherit path;
          }
        ))
      ];
    in
    {
      packages = {
        gha-path-changes = pkgs.callPackage ./packages/gha-path-changes { };
        gha-job-summary = pkgs.callPackage ./packages/gha-job-summary { };
        pipeline-graph = pkgs.callPackage ./packages/pipeline-graph { };
      }
      // lib.mapAttrs' (
        name: profile:
        lib.nameValuePair "profile-${name}" (
          pkgs.buildEnv {
            name = "profile-${name}";
            pathsToLink = [ "/bin" ];
            paths = profile.packages (pkgs // config.packages);
          }
        )
      ) cfg.profiles;

      legacyPackages = lib.mkMerge [
        # Child pipeline legacyPackages for GitLab CI: ci-pipeline-gitlab-ci-{parent}-{child}
        # Required by mkGitlabDispatchJobs which references these by name in generated nix build commands.
        (lib.mkMerge (
          lib.mapAttrsToList (
            parentName: parentValue:
            lib.mapAttrs' (childName: childValue: {
              name = "ci-pipeline-gitlab-ci-${parentName}-${childName}";
              value = childValue.gitlab-ci.file;
            }) parentValue.pipelines
          ) cfg.pipelines
        ))

        # Bundle packages: one derivation per backend containing all pipeline files.
        # Used by git hooks to avoid N separate nix build invocations (one eval each).
        {
          ci-pipelines-github-actions = pkgs.linkFarm "ci-pipelines-github-actions" (
            allPipelineFiles (p: p.github-actions.file) ++ actionFiles
          );
          ci-pipelines-gitlab-ci = pkgs.linkFarm "ci-pipelines-gitlab-ci" (
            allPipelineFiles (p: p.gitlab-ci.file)
          );
        }
      ];
    };
}
