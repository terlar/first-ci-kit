{ lib, ... }:

let
  eval =
    modules:
    (lib.evalModules {
      modules = [ ../../top-level ] ++ modules;
    }).config;

  # `packages` throws: rendering must never apply it (stays free of nixpkgs).
  profiles = {
    profiles.tools.packages = _: throw "profile packages applied during rendering";
    profileRegistry.file = "ci/registry.json";
  };

  ghSteps =
    cfg: pipeline: job:
    cfg.pipelines.${pipeline}.github-actions.settings.jobs.${job}.steps;
  runs =
    steps:
    lib.filter (s: s == null || !lib.hasPrefix "actions/checkout@" s) (
      map (s: s.run or s.uses or null) steps
    );
  hasInfix = infix: lib.any (s: s != null && lib.hasInfix infix s);

  # Names of the shell functions defined in a step's `run` text.
  definedFunctions =
    run:
    lib.pipe run [
      (lib.splitString "\n")
      (map (builtins.match "([a-z_]+)\\(\\) \\{.*"))
      (lib.filter (match: match != null))
      (map lib.head)
    ];
in
{
  test-profiles-github-enter-step-order = {
    expr =
      let
        cfg = eval [
          profiles
          {
            pipelines.p.jobs.j = {
              profile = "tools";
              steps = [ { run = "setup"; } ];
              commands = [ "tool --version" ];
            };
          }
        ];
        r = runs (ghSteps cfg "p" "j");
      in
      {
        first = lib.elemAt r 0;
        enter = hasInfix "profile_enter tools" [ (lib.elemAt r 1) ];
        registry = hasInfix "PROFILE_REGISTRY=ci/registry.json" [ (lib.elemAt r 1) ];
        last = lib.last r;
      };
    expected = {
      first = "setup";
      enter = true;
      registry = true;
      last = "tool --version";
    };
  };

  test-profiles-github-native-action = {
    expr =
      let
        cfg = eval [
          profiles
          {
            pipelines.p = {
              github-actions.stepBlocks.mode = "native";
              jobs.j = {
                profile = "tools";
                checkout = true;
              };
            };
          }
        ];
      in
      {
        uses = lib.elem "./.github/actions/profile-enter" (runs (ghSteps cfg "p" "j"));
        action = hasInfix "profile_enter '\${{ inputs.profile }}'" (
          map (s: s.run or null) cfg.pipelines.p.github-actions.compositeActions.profile-enter.runs.steps
        );
      };
    expected = {
      uses = true;
      action = true;
    };
  };

  test-profiles-gitlab-enter-before-commands = {
    expr =
      let
        cfg = eval [
          profiles
          {
            pipelines.p.jobs.j = {
              profile = "tools";
              commands = [ "tool --version" ];
            };
          }
        ];
        script = cfg.pipelines.p.gitlab-ci.settings.j.script;
      in
      {
        enter = hasInfix "profile_enter tools" (lib.init script);
        last = lib.last script;
      };
    expected = {
      enter = true;
      last = "tool --version";
    };
  };

  test-profiles-process-compose-enter-before-commands = {
    expr =
      let
        cfg = eval [
          profiles
          {
            pipelines.p.jobs.j = {
              profile = "tools";
              commands = [ "tool --version" ];
            };
          }
        ];
        # One command string: one shell, so profile_enter's PATH export carries.
        command =
          (lib.evalModules {
            modules = [
              { _module.freeformType = lib.types.anything; }
              cfg.pipelines.p.process-compose.settings
            ];
          }).config.processes.j.command;
      in
      {
        enter = lib.hasInfix "profile_enter tools" command;
        last = lib.last (lib.splitString "\n" command);
      };
    expected = {
      enter = true;
      last = "tool --version";
    };
  };

  test-profiles-unknown-profile = {
    expr =
      let
        cfg = eval [
          profiles
          { pipelines.p.jobs.j.profile = "nope"; }
        ];
      in
      (builtins.tryEval (builtins.deepSeq (ghSteps cfg "p" "j") true)).success;
    expected = false;
  };

  test-profiles-no-block-without-profiles = {
    expr = (eval [ { pipelines.p = { }; } ]).pipelines.p.stepBlocks ? profile-enter;
    expected = false;
  };

  test-profiles-warmup = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profiles.more.packages = _: throw "applied";
            profileCache = {
              url = "https://example.cachix.org";
              warmup = {
                enable = true;
                pipeline = "p";
                uploadFlakeInputs = true;
                flakeInputsDirs = [
                  "."
                  "./dev"
                ];
                job.steps = [ { run = "setup"; } ];
              };
            };
            pipelines.p = { };
          }
        ];
        r = runs (ghSteps cfg "p" "warm-profile-cache");
        uploadJob = cfg.pipelines.p.github-actions.settings.jobs.upload-flake-inputs;
        uploadSteps = ghSteps cfg "p" "upload-flake-inputs";
      in
      {
        first = lib.elemAt r 0;
        more = hasInfix "profile_cache more" [ (lib.elemAt r 1) ];
        tools = hasInfix "profile_cache tools" [ (lib.elemAt r 2) ];
        checkCommand =
          hasInfix "nix path-info --option narinfo-cache-negative-ttl 0 --store https://example.cachix.org"
            [ (lib.elemAt r 1) ];
        uploadName = uploadJob.name;
        uploadMatrix = map (e: e.DIR) uploadJob.strategy.matrix.include;
        uploadFailFast = uploadJob.strategy.fail-fast;
        uploadEnv = uploadJob.env.DIR;
        upload = hasInfix "profile_flake_inputs_upload \"$DIR\" nix copy --to https://example.cachix.org" (
          map (s: s.run or null) uploadSteps
        );
      };
    expected = {
      first = "setup";
      more = true;
      tools = true;
      checkCommand = true;
      uploadMatrix = [
        "."
        "./dev"
      ];
      uploadName = "Upload flake inputs (\${{ matrix.DIR }})";
      uploadFailFast = false;
      uploadEnv = "\${{ matrix.DIR }}";
      upload = true;
    };
  };

  test-profiles-warmup-gitlab = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profileCache = {
              url = "https://example.cachix.org";
              warmup = {
                enable = true;
                pipeline = "p";
                uploadFlakeInputs = true;
                job.commands = [ "after" ];
              };
            };
            pipelines.p = { };
          }
        ];
        script = cfg.pipelines.p.gitlab-ci.settings.warm-profile-cache.script;
        uploadJob = cfg.pipelines.p.gitlab-ci.settings.upload-flake-inputs;
      in
      {
        cache = hasInfix "profile_cache tools" script;
        last = lib.last script;
        uploadMatrix = uploadJob.parallel.matrix;
        upload = hasInfix "profile_flake_inputs_upload \"$DIR\" nix copy --to https://example.cachix.org" uploadJob.script;
      };
    expected = {
      cache = true;
      last = "after";
      uploadMatrix = [
        {
          DIR = [ "." ];
          variant = [ "0" ];
        }
      ];
      upload = true;
    };
  };

  test-profiles-warmup-native-actions = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profileCache = {
              url = "https://example.cachix.org";
              warmup = {
                enable = true;
                pipeline = "p";
                uploadFlakeInputs = true;
              };
            };
            pipelines.p.github-actions.stepBlocks.mode = "native";
          }
        ];
        actions = cfg.pipelines.p.github-actions.compositeActions;
        actionRun = name: (lib.head actions.${name}.runs.steps).run;
      in
      {
        uses = lib.filter (lib.hasPrefix "./") (runs (ghSteps cfg "p" "warm-profile-cache"));
        names = map (s: s.name or null) (ghSteps cfg "p" "warm-profile-cache");
        uploadUses = lib.filter (lib.hasPrefix "./") (runs (ghSteps cfg "p" "upload-flake-inputs"));
        cache = lib.hasInfix "profile_cache '\${{ inputs.profile }}'" (actionRun "profile-cache");
        upload = lib.hasInfix "profile_flake_input_paths" (actionRun "profile-upload-flake-inputs");
        uploadHasPrecheck = lib.hasInfix "profile_is_cached" (actionRun "profile-upload-flake-inputs");
        # Each action defines only the functions it calls.
        functions = {
          cache = definedFunctions (actionRun "profile-cache");
          upload = definedFunctions (actionRun "profile-upload-flake-inputs");
        };
        # Comments (except shellcheck directives) and blank lines are stripped.
        comments = lib.filter (line: builtins.match "[[:space:]]*#.*" line != null) (
          lib.splitString "\n" (actionRun "profile-cache")
        );
      };
    expected = {
      uses = [ "./.github/actions/profile-cache" ];
      names = [
        null
        "Cache profile tools"
      ];
      uploadUses = [ "./.github/actions/profile-upload-flake-inputs" ];
      cache = true;
      upload = true;
      uploadHasPrecheck = false;
      comments = [ "\t# shellcheck disable=SC2016 # \${...} is Nix interpolation" ];
      functions = {
        cache = [
          "profile_path"
          "profile_cache"
          "profile_is_cached"
        ];
        upload = [
          "profile_flake_input_paths"
          "profile_flake_inputs_upload"
        ];
      };
    };
  };

  # Pipeline modules get top-level profiles as a module arg, names only.
  test-profiles-pipeline-module-arg = {
    expr =
      let
        cfg = eval [
          profiles
          {
            pipelines.p =
              { profiles, ... }:
              {
                jobSets = lib.mapAttrs' (
                  name: _:
                  lib.nameValuePair "profile-${name}" {
                    tags = [ "profile:${name}" ];
                    jobDefaults.profile = name;
                  }
                ) profiles;
                jobs.j = {
                  tags = [ "profile:tools" ];
                  commands = [ "tool" ];
                };
              };
          }
        ];
        steps = ghSteps cfg "p" "j";
      in
      {
        enters = hasInfix "profile_enter tools" (runs steps);
        last = (lib.last steps).run;
      };
    expected = {
      enters = true;
      last = "tool";
    };
  };

  # Every warmup branch watches the registry and the uploaded flake inputs' locks.
  test-profiles-warmup-change-paths = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profileCache.warmup = {
              enable = true;
              pipeline = "p";
              uploadFlakeInputs = true;
              uploadCommand = "upload";
              flakeInputsDirs = [
                "."
                "./dev/"
              ];
              job.branches = {
                main.changes.paths = [ "ci/warmup.nix" ];
                release = { };
              };
            };
            pipelines.p = { };
          }
        ];
        paths = job: lib.mapAttrs (_: b: b.changes.paths) cfg.pipelines.p.jobs.${job}.branches;
      in
      {
        cache = paths "warm-profile-cache";
        upload = paths "upload-flake-inputs";
      };
    expected = {
      cache = {
        main = [
          "ci/warmup.nix"
          "ci/registry.json"
          "flake.lock"
          "dev/flake.lock"
        ];
        release = [
          "ci/registry.json"
          "flake.lock"
          "dev/flake.lock"
        ];
      };
      upload = {
        main = [
          "ci/warmup.nix"
          "ci/registry.json"
          "flake.lock"
          "dev/flake.lock"
        ];
        release = [
          "ci/registry.json"
          "flake.lock"
          "dev/flake.lock"
        ];
      };
    };
  };

  # "./" prefixes are stripped; mkForce replaces the default paths.
  test-profiles-warmup-change-paths-normalise-force = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profileRegistry.file = lib.mkForce "./ci/registry.json";
            profileCache.warmup = {
              enable = true;
              pipeline = "p";
              uploadFlakeInputs = true;
              uploadCommand = "upload";
              flakeInputsDirs = [ "./" ];
              job.branches = {
                main = { };
                only.changes.paths = lib.mkForce [ "x" ];
              };
            };
            pipelines.p = { };
          }
        ];
      in
      lib.mapAttrs (_: b: b.changes.paths) cfg.pipelines.p.jobs.warm-profile-cache.branches;
    expected = {
      main = [
        "ci/registry.json"
        "flake.lock"
      ];
      only = [ "x" ];
    };
  };

  test-profiles-warmup-upload-needs-command = {
    expr =
      let
        cfg = eval [
          profiles
          {
            profileCache.warmup = {
              enable = true;
              pipeline = "p";
              uploadFlakeInputs = true;
            };
            pipelines.p = { };
          }
        ];
      in
      (builtins.tryEval (builtins.deepSeq (ghSteps cfg "p" "upload-flake-inputs") true)).success;
    expected = false;
  };
}
