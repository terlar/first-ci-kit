{ lib, ... }:

{
  # Lazy pre-commit hooks for CI profiles: a profile carries
  # pre-commit-config-lazy, and each hook fetches its closure on first run.
  perSystem =
    { config, pkgs, ... }:
    let
      enabledHooks = lib.filterAttrs (_: hook: hook.enable) config.pre-commit.settings.hooks;

      # Keyed by hook.id (may differ from the attr name), matching rawConfig.
      hookPackages = lib.mapAttrs' (
        _: hook:
        lib.nameValuePair "pre-commit-hook-${hook.id}" (
          pkgs.writeShellScript "pre-commit-hook-${hook.id}" ''exec ${hook.entry} "$@"''
        )
      ) enabledHooks;

      lazyHook = pkgs.writeShellApplication {
        name = "pre-commit-lazy-hook";
        # nix and nix-store come from the host (CI runner).
        runtimeInputs = [ pkgs.flock ];
        text = ''
          id="$1" path="$2"
          shift 2
          if ! nix-store --realise "$path" >/dev/null 2>&1; then
            # Hooks run in parallel: build all closures once, under a lock.
            exec 9>"''${TMPDIR:-/tmp}/pre-commit-hook-closures.lock"
            flock 9
            if ! nix-store --realise "$path" >/dev/null 2>&1; then
              echo "pre-commit-hook-$id not in nix cache, building hook closures from flake" >&2
              nix build --extra-experimental-features 'nix-command flakes' --no-link .#pre-commit-hook-closures
            fi
            flock -u 9
          fi
          exec "$path" "$@"
        '';
      };

      inherit (config.pre-commit.settings) rawConfig;
      lazyEntry =
        hook:
        hook
        // {
          entry = lib.escapeShellArgs [
            (lib.getExe lazyHook)
            hook.id
            # Context discarded so the config does not pull every hook closure.
            (builtins.unsafeDiscardStringContext hookPackages."pre-commit-hook-${hook.id}".outPath)
          ];
        };
    in
    {
      legacyPackages = hookPackages // {
        pre-commit-hook-closures = pkgs.linkFarm "pre-commit-hook-closures" (
          lib.mapAttrs' (name: lib.nameValuePair "bin/${name}") hookPackages
        );
        pre-commit-config-lazy = (pkgs.formats.json { }).generate "pre-commit-config-lazy.json" (
          rawConfig
          // {
            repos = map (repo: repo // { hooks = map lazyEntry repo.hooks; }) rawConfig.repos;
          }
        );
      };
    };
}
