{ lib, config, ... }:

let
  cfg = config;
  profileNames = lib.attrNames cfg.profiles;

  # Comments (except shellcheck directives) and blank lines dropped: inlined into every step.
  # shortcut: line-based, so main.bash must not use heredocs or multi-line strings with such lines.
  functions = lib.pipe ../../../packages/profile-scripts/main.bash [
    builtins.readFile
    (lib.splitString "\n")
    (lib.filter (
      line:
      builtins.match "[[:space:]]*(#.*)?" line == null
      || builtins.match "[[:space:]]*# shellcheck .*" line != null
    ))
    (lib.concatStringsSep "\n")
  ];

  # Script text rendered into steps; see packages/profile-scripts/main.bash.
  # Never reads the registry or applies `packages`: rendering stays free of nixpkgs.
  script =
    call:
    lib.concatStringsSep "\n" [
      "PROFILE_REGISTRY=${lib.escapeShellArg cfg.profileRegistry.file}"
      "PROFILE_SYSTEM=${lib.escapeShellArg cfg.profileRegistry.system}"
      functions
      ''profile_is_cached() { ${cfg.profileCache.checkCommand} "$1" >/dev/null 2>&1; }''
      call
    ];

  checkProfile =
    name:
    # Native composite actions render with a `${{ inputs.profile }}` placeholder.
    lib.throwIfNot (
      lib.hasPrefix "\${{" name || lib.elem name profileNames
    ) "first-ci-kit: unknown profile ${name}, expected one of: ${toString profileNames}" name;

  warmup = cfg.profileCache.warmup;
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
          [ { run = script "profile_enter ${lib.escapeShellArg (checkProfile inputs.profile)}"; } ];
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
              name = "Cache profile-${inputs.profile}";
              run = script "profile_cache ${lib.escapeShellArg (checkProfile inputs.profile)}";
            }
          ];
      };

      stepBlocks.profile-upload-flake-inputs = lib.mkIf warmup.uploadFlakeInputs {
        description = "Upload flake inputs to the cache";
        steps = _: [
          {
            name = "Upload flake inputs";
            # Paths collected first so a failed archive or eval fails the step.
            run =
              lib.throwIf (warmup.uploadCommand == "")
                "first-ci-kit: profileCache.warmup.uploadFlakeInputs needs profileCache.url or uploadCommand"
                (script ''
                  paths=$(profile_flake_input_paths) || exit 1
                  xargs -r ${warmup.uploadCommand} <<<"$paths"
                '');
          }
        ];
      };

      pipelines.${warmup.pipeline}.jobs.${warmup.jobName} = {
        imports = [ warmup.job ];
        # Between the job's own (setup) steps and its commands (mkAfter).
        steps = lib.mkOrder 1400 (
          map (name: {
            block = "profile-cache";
            inputs.profile = name;
          }) profileNames
          ++ lib.optional warmup.uploadFlakeInputs { block = "profile-upload-flake-inputs"; }
        );
      };
    })
  ];
}
