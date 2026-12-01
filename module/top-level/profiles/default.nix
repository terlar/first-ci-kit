{ lib, config, ... }:

let
  cfg = config;
  profileNames = lib.attrNames cfg.profiles;

  # Script text rendered into steps; see packages/profile-scripts/main.bash.
  # Never reads the registry or applies `packages`: rendering stays free of nixpkgs.
  script =
    call:
    lib.concatStringsSep "\n" [
      "PROFILE_REGISTRY=${lib.escapeShellArg cfg.profileRegistry.file}"
      "PROFILE_SYSTEM=${lib.escapeShellArg cfg.profileRegistry.system}"
      (builtins.readFile ../../../packages/profile-scripts/main.bash)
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
      pipelines.${warmup.pipeline}.jobs.${warmup.jobName} = {
        imports = [ warmup.job ];
        # Between the job's own (setup) steps and its commands (mkAfter).
        steps = lib.mkOrder 1400 (
          map (name: {
            name = "Cache profile-${name}";
            run = script "profile_cache ${lib.escapeShellArg name}";
          }) profileNames
          ++ lib.optional warmup.uploadFlakeInputs {
            name = "Upload flake inputs";
            run =
              lib.throwIf (warmup.uploadCommand == "")
                "first-ci-kit: profileCache.warmup.uploadFlakeInputs needs profileCache.url or uploadCommand"
                (script ''
                  # Collected first so a failed archive or eval fails the step.
                  paths=$(profile_flake_input_paths) || exit 1
                  xargs -r ${warmup.uploadCommand} <<<"$paths"
                '');
          }
        );
      };
    })
  ];
}
