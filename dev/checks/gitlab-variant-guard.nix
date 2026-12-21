{
  lib,
  pkgs,
}:

let
  eval =
    (lib.evalModules {
      modules = [
        ../../module
        {
          jobFactories.codeql = {
            mode = "matrix";
            matrixJobName = "analyze";
            variantArgs.name = "language";
            fn =
              { language, paths }:
              {
                jobs."analyze-${language}" = {
                  branches.main = {
                    changes.paths = paths ++ [ ".github/workflows/codeql.yml" ];
                    triggers.onPush = true;
                  };
                  commands = [ "echo RAN" ];
                };
              };
            applications = [
              {
                language = "go";
                paths = [ "**/*.go" ];
              }
              {
                language = "docs";
                paths = [ "docs/*.md" ];
              }
            ];
          };
        }
      ];
    }).config.gitlab-ci.settings;

  guard = lib.head eval.analyze.before_script;
in
pkgs.runCommand "test-gitlab-variant-guard"
  {
    nativeBuildInputs = [
      pkgs.git
      pkgs.dash
      pkgs.gnused
      pkgs.gnugrep
    ];
  }
  ''
    set -euo pipefail
    cat > guard.sh <<'GUARD'
    ${guard}
    echo RAN
    GUARD

    export HOME=$PWD GIT_CONFIG_GLOBAL=/dev/null
    git init -q -b main repo
    cd repo
    git config user.email t@e.x
    git config user.name t
    git config commit.gpgsign false
    mkdir -p src docs .github/workflows
    touch src/a.go docs/a.md README
    git add . && git commit -qm base
    base=$(git rev-parse HEAD)
    # the guard fetches the base from origin
    git init -q --bare ../origin
    git remote add origin "$PWD/../origin"
    git push -q origin main

    run() { # variant, base sha
      variant=$1 CI_MERGE_REQUEST_DIFF_BASE_SHA=''${2:-} CI_COMMIT_BEFORE_SHA= dash -e ../guard.sh
    }
    expect() { # name, want, got
      [ "$2" = "$3" ] || { echo "FAIL $1: want '$2' got '$3'"; exit 1; }
      echo "ok $1"
    }

    echo x > src/b.go; git add .; git commit -qm go; git push -q origin main
    expect "go variant runs on .go change" RAN "$(run go "$base" | tail -1)"
    expect "docs variant skipped on .go change" "$(printf 'No changes for variant docs, skipping.')" "$(run docs "$base" | tail -1)"

    echo y > docs/b.md; git add .; git commit -qm md; git push -q origin main
    expect "docs variant runs on md change" RAN "$(run docs "$base" | tail -1)"

    base2=$(git rev-parse HEAD)
    echo z > .github/workflows/codeql.yml; git add .; git commit -qm wf; git push -q origin main
    expect "workflow path triggers all variants (go)" RAN "$(run go "$base2" | tail -1)"
    expect "workflow path triggers all variants (docs)" RAN "$(run docs "$base2" | tail -1)"

    expect "no diff base always runs" RAN "$(run docs "" | tail -1)"
    expect "zero sha base always runs" RAN "$(run docs 0000000000000000000000000000000000000000 | tail -1)"

    touch $out
  ''
