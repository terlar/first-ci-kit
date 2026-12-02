{ lib, config, ... }:

let
  cfg = config;
  profileNames = lib.attrNames cfg.profiles;

  # Function `name` from packages/profile-scripts/<name>.bash. Sourced into
  # steps, so the functions never call exit or change shell options.
  # Comments (except shellcheck disable directives) and blank lines dropped.
  # shortcut: line-based, so the scripts must not use heredocs; parse properly if they do.
  readFunction =
    name:
    lib.pipe ../../../packages/profile-scripts/${name}.bash [
      builtins.readFile
      (lib.splitString "\n")
      (lib.filter (
        line:
        builtins.match "[[:space:]]*(#.*)?" line == null
        || builtins.match "[[:space:]]*# shellcheck disable.*" line != null
      ))
      lib.concatLines
    ];

  # `run` text for a step: registry variables, the named functions, then `call`.
  # Never reads the registry or applies `packages`: rendering stays free of nixpkgs.
  mkRun =
    { functions, call }:
    lib.concatStrings (
      [
        "PROFILE_REGISTRY=${lib.escapeShellArg cfg.profileRegistry.file}\n"
        "PROFILE_SYSTEM=${lib.escapeShellArg cfg.profileRegistry.system}\n"
      ]
      ++ map readFunction functions
      ++ [ call ]
    );

  checkProfile =
    name:
    # Native composite actions render with a `${{ inputs.profile }}` placeholder.
    lib.throwIfNot (
      lib.hasPrefix "\${{" name || lib.elem name profileNames
    ) "first-ci-kit: unknown profile ${name}, expected one of: ${toString profileNames}" name;

  warmup = cfg.profileCache.warmup;

  # "." -> "flake.lock", "./dev/" -> "dev/flake.lock"
  flakeLockPath =
    dir:
    let
      d = lib.removeSuffix "/" (lib.removePrefix "./" dir);
    in
    if d == "." || d == "" then "flake.lock" else "${d}/flake.lock";

  changePaths = [
    (lib.removePrefix "./" cfg.profileRegistry.file)
  ]
  ++ lib.optionals warmup.uploadFlakeInputs (map flakeLockPath warmup.flakeInputsDirs);

  # Both warmup jobs get the user's setup steps and the same change detection.
  warmupJob = {
    imports = [
      warmup.job
      # Every branch the job defines also watches what changes profiles
      # (the registry) and, when uploading them, the flake inputs.
      {
        options.branches = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submoduleWith {
              modules = [ { changes.paths = changePaths; } ];
            }
          );
        };
      }
    ];
  };
in
{
  imports = [ ./interface.nix ];

  config = lib.mkMerge [
    (lib.mkIf (cfg.profiles != { }) {
      stepBlocks.profile-enter = {
        description = "Put a CI profile's tools on PATH";
        inputs.profile.description = "Profile name";
        steps =
          { inputs }:
          [
            {
              run = mkRun {
                functions = [
                  "profile_path"
                  "profile_enter"
                ];
                call = "profile_enter ${lib.escapeShellArg (checkProfile inputs.profile)}";
              };
            }
          ];
      };
    })

    (lib.mkIf warmup.enable {
      stepBlocks.profile-cache = {
        description = "Build a CI profile unless it is already cached";
        inputs.profile.description = "Profile name";
        steps =
          { inputs }:
          [
            {
              run = mkRun {
                functions = [
                  "profile_path"
                  "profile_cache"
                ];
                call = ''
                  profile_is_cached() { ${cfg.profileCache.checkCommand} "$1" >/dev/null 2>&1; }
                  profile_cache ${lib.escapeShellArg (checkProfile inputs.profile)}
                '';
              };
            }
          ];
      };

      stepBlocks.profile-upload-flake-inputs = lib.mkIf warmup.uploadFlakeInputs {
        description = "Upload flake inputs to the cache";
        steps = _: [
          {
            run = mkRun {
              functions = [
                "profile_flake_input_paths"
                "profile_flake_inputs_upload"
              ];
              call = ''
                profile_is_cached() { ${cfg.profileCache.checkCommand} "$@" >/dev/null 2>&1; }
                profile_flake_inputs_upload "$DIR" ${warmup.uploadCommand}
              '';
            };
          }
        ];
      };

      pipelines.${warmup.pipeline}.jobs = lib.mkMerge [
        {
          ${warmup.jobName} = {
            imports = [ warmupJob ];
            # Between the job's own (setup) steps and its commands (mkAfter).
            steps = lib.mkOrder 1400 (
              map (name: {
                name = "Cache profile ${name}";
                block = "profile-cache";
                inputs.profile = name;
              }) profileNames
            );
          };
        }

        (lib.mkIf warmup.uploadFlakeInputs (
          lib.throwIf (warmup.uploadCommand == "")
            "first-ci-kit: profileCache.warmup.uploadFlakeInputs needs profileCache.url or uploadCommand"
            {
              ${warmup.uploadJobName} = {
                imports = [ warmupJob ];
                github-actions = {
                  name = lib.mkForce "Upload flake inputs";
                  strategy = {
                    fail-fast = false;
                    matrix.dir = warmup.flakeInputsDirs;
                  };
                  env.DIR = "\${{ matrix.dir }}";
                };
                gitlab-ci.parallel.matrix = [ { DIR = warmup.flakeInputsDirs; } ];
                steps = lib.mkOrder 1400 [
                  {
                    name = "Upload flake inputs";
                    block = "profile-upload-flake-inputs";
                  }
                ];
              };
            }
        ))
      ];
    })
  ];
}
