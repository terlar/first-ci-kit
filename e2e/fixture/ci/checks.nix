{
  # Matrix variants, each with its own changes.paths.
  first-ci-kit.pipelines.default.jobFactories.checks = {
    mode = "matrix";
    matrixJobName = "checks";
    variantArgs.name = "check";
    fn =
      { check, paths }:
      {
        jobs."checks-${check}" = {
          # alpine has no git, which the GitLab variant guard needs to diff.
          gitlab-ci.image = {
            name = "alpine/git";
            entrypoint = [ "" ];
          };
          branches.default = {
            changes.paths = paths ++ [ "ci/**" ];
            triggers.onPush = true;
            triggers.onMergeRequest = true;
          };
          commands = [ "echo running check ${check}" ];
        };
      };
    applications = [
      {
        check = "tf";
        paths = [ "terraform/**/*.tf" ];
      }
      {
        check = "shell";
        paths = [ "**/*.sh" ];
      }
      {
        check = "docs";
        paths = [
          "docs/**"
          "README.md"
        ];
      }
    ];
  };
}
