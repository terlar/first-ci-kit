{ ci-lib, ... }:

let
  inherit (ci-lib.gitlab-ci) toGitlabChangesPath;
in
{
  # GitLab treats a trailing `**` like `*`, so recursion needs `/**/*`.
  test-lib-gitlab-changes-path-trailing-globstar = {
    expr = toGitlabChangesPath "terraform/app/**";
    expected = "terraform/app/**/*";
  };

  test-lib-gitlab-changes-path-bare-globstar = {
    expr = toGitlabChangesPath "**";
    expected = "**/*";
  };

  test-lib-gitlab-changes-path-leaves-other-globs = {
    expr = map toGitlabChangesPath [
      "src/**/*"
      "**/*.go"
      "docs/*"
      "README.md"
      "a/**/b.txt"
    ];
    expected = [
      "src/**/*"
      "**/*.go"
      "docs/*"
      "README.md"
      "a/**/b.txt"
    ];
  };
}
