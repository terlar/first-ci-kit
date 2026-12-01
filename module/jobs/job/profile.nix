{ lib, config, ... }:

{
  # After the job's own (setup) steps, before `commands` (mkAfter).
  steps = lib.mkIf (config.profile != null) (
    lib.mkOrder 1400 [
      {
        block = "profile-enter";
        inputs.profile = config.profile;
      }
    ]
  );
}
