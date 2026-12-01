{ lib, config, ... }:

{
  # After the job's own (setup) steps, before `commands` (mkAfter).
  steps = lib.mkIf (config.profile != null) (
    lib.mkOrder 1400 [
      {
        name = "Enter profile ${config.profile}";
        block = "profile-enter";
        inputs.profile = config.profile;
      }
    ]
  );
}
