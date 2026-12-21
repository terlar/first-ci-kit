{
  lib,
  ci-lib,
  test-lib,
  ...
}:

let
  inherit (ci-lib.variants) ref;

  codeql = mode: {
    jobFactories.codeql = {
      inherit mode;
      matrixJobName = "analyze";
      variantArgs.steps = "steps";
      variantArgs.name = "language";
      fn =
        {
          language,
          buildMode,
          paths,
          steps ? [ ],
        }:
        {
          jobs."analyze-${language}" = {
            branches.main = {
              changes.paths = paths ++ [ ".github/workflows/codeql.yml" ];
              triggers.onPush = true;
            };
            steps = steps ++ [
              {
                github-actions = {
                  uses = "github/codeql-action/init@v4";
                  "with" = {
                    languages = language;
                    build-mode = buildMode;
                  };
                };
              }
              { run = "analyze /language:${language}"; }
            ];
          };
        };
      applications = [
        {
          language = "go";
          buildMode = "autobuild";
          paths = [ "**/*.go" ];
          steps = [ { run = "setup-go"; } ];
        }
        {
          language = "actions";
          buildMode = "none";
          paths = [ ".github/**" ];
        }
      ];
    };
  };

  gh = test-lib.eval-github-actions;
  gl = test-lib.eval-gitlab-ci;
  guard = "!matrix.changes-key || fromJSON(needs.changes.outputs.changes)[matrix.changes-key] == true";
in
{
  test-variants-factory-jobs-mode = {
    expr = lib.attrNames (lib.removeAttrs (gh (codeql "jobs")).jobs [ "changes" ]);
    expected = [
      "analyze-actions"
      "analyze-go"
    ];
  };

  test-variants-factory-matrix-github = {
    expr =
      let
        settings = gh (codeql "matrix");
        job = settings.jobs.analyze;
      in
      {
        inherit (job)
          name
          strategy
          needs
          steps
          ;
        jobs = lib.attrNames settings.jobs;
        paths = lib.sort lib.lessThan (
          lib.splitString "\n" (lib.elemAt settings.jobs.changes.steps 1).env.DIFF_PATHS
        );
      };
    expected = {
      name = "analyze (\${{ matrix.variant }})";
      needs = [ "changes" ];
      jobs = [
        "analyze"
        "changes"
      ];
      strategy = {
        fail-fast = false;
        matrix.include = [
          {
            variant = "actions";
            language = "actions";
            buildMode = "none";
            changes-key = "analyze-actions";
          }
          {
            variant = "go";
            language = "go";
            buildMode = "autobuild";
            changes-key = "analyze-go";
          }
        ];
      };
      steps = [
        { uses = "actions/checkout@v7"; }
        {
          run = "setup-go";
          "if" = "\${{ (${guard}) && (matrix.variant == 'go') }}";
        }
        {
          uses = "github/codeql-action/init@v4";
          "with" = {
            languages = "\${{ matrix.language }}";
            build-mode = "\${{ matrix.buildMode }}";
          };
          "if" = "\${{ ${guard} }}";
        }
        {
          run = "analyze /language:\${{ matrix.language }}";
          "if" = "\${{ ${guard} }}";
        }
      ];
      paths = [
        "analyze-actions:.github/**|.github/workflows/codeql.yml"
        "analyze-go:**/*.go|.github/workflows/codeql.yml"
        "analyze:**/*.go|.github/workflows/codeql.yml|.github/**"
      ];
    };
  };

  test-variants-factory-matrix-gitlab = {
    expr =
      let
        job = (gl (codeql "matrix")).analyze;
      in
      {
        inherit (job) parallel script;
        guard = lib.hasInfix "go) re='^((.*/)?[^/]*\\.go|\\.github/workflows/codeql\\.yml)$' ;;" (
          lib.head job.before_script
        );
        changes = (lib.head job.rules).changes.paths;
      };
    expected = {
      parallel.matrix = [
        {
          variant = [ "actions" ];
          language = [ "actions" ];
          buildMode = [ "none" ];
        }
        {
          variant = [ "go" ];
          language = [ "go" ];
          buildMode = [ "autobuild" ];
        }
      ];
      script = [
        "if [ \"$variant\" = go ]; then\nsetup-go\nfi"
        "analyze /language:\${language}"
      ];
      guard = true;
      changes = [
        "**/*.go"
        ".github/workflows/codeql.yml"
        ".github/**"
      ];
    };
  };

  test-variants-factory-matrix-rejects-branching = {
    expr =
      let
        settings = gh {
          jobFactories.bad = {
            mode = "matrix";
            fn =
              { language }:
              {
                jobs."a-${language}".commands = lib.optional (language == "go") "go build";
              };
            applications = [
              { language = "go"; }
              { language = "js"; }
            ];
          };
        };
      in
      (builtins.tryEval settings.jobs.bad.steps).success;
    expected = false;
  };

  test-variants-job-ref-gitlab = {
    expr =
      (gl {
        jobs.j = {
          variants.a.vars.dir = "a";
          env.DIR = ref "dir";
        };
      }).j.variables;
    expected.DIR = "\${dir}";
  };

  test-variants-github-env = {
    expr = (gh { jobs.j.variants.a.vars.dir = "a"; }).jobs.j.env;
    expected = {
      dir = "\${{ matrix.dir }}";
      variant = "\${{ matrix.variant }}";
    };
  };

  test-variants-rejects-unsafe-name = {
    expr = (builtins.tryEval (gh { jobs.j.variants."a'b".vars.x = "a"; }).jobs.j.strategy).success;
    expected = false;
  };

  test-variants-rejects-change-key-clash = {
    expr =
      (builtins.tryEval
        (gh {
          jobs.foo.variants.go.changes = [ "**/*.go" ];
          jobs.foo-go.commands = [ "x" ];
        }).jobs.changes.steps
      ).success;
    expected = false;
  };

  test-variants-factory-rejects-duplicate-names = {
    expr =
      (builtins.tryEval
        (gh {
          jobFactories.dup = {
            mode = "matrix";
            variantArgs.name = "n";
            fn =
              { x, ... }:
              {
                jobs."j-${x}".commands = [ "run ${x}" ];
              };
            applications = [
              {
                n = "same";
                x = "a";
              }
              {
                n = "same";
                x = "b";
              }
            ];
          };
        }).jobs.dup.strategy
      ).success;
    expected = false;
  };
}
