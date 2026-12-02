{ lib, config, ... }:

let
  inherit (lib) types;
  cfg = config;
in
{
  options = {
    profiles = lib.mkOption {
      type = types.attrsOf (
        types.submodule {
          options.packages = lib.mkOption {
            type = types.functionTo (types.listOf types.package);
            description = ''
              Packages included in the profile, selected from nixpkgs merged
              with the flake's own `packages`.
            '';
            example = lib.literalExpression "ps: [ ps.renovate ps.nix-update ]";
          };
        }
      );
      default = { };
      description = ''
        CI profiles: named sets of tools that jobs put on `PATH` from a
        prebuilt store path instead of evaluating the flake. Each becomes
        `packages.profile-<name>` (a `buildEnv` of `/bin`). Jobs select one
        with `profile`; the store paths are recorded in
        `profileRegistry.file` by the `first-ci-kit-profile-registry` hook.

        Pipeline modules receive them as the `profiles` module argument, so
        they can derive configuration such as jobSets from the profile names.
        Use only the names there: applying `packages` while rendering would
        require nixpkgs.
      '';
    };

    profileRegistry = {
      file = lib.mkOption {
        type = types.str;
        default = "profile-registry.json";
        description = "Registry file mapping `profile-<name>` to its store path, relative to the repository root.";
        example = "ci/profile-registry.json";
      };
      system = lib.mkOption {
        type = types.str;
        default = "x86_64-linux";
        description = "System whose profile store paths are recorded in the registry (the CI runners' system).";
      };
    };

    profileCache = {
      url = lib.mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Binary cache URL queried by the default `checkCommand`.";
        example = "https://example.cachix.org";
      };

      checkCommand = lib.mkOption {
        type = types.str;
        default =
          if cfg.profileCache.url == null then
            "false"
          else
            # Bypass negative narinfo caching: ~/.cache/nix is often restored
            # from CI caches and may claim recently pushed paths are missing.
            "nix path-info --option narinfo-cache-negative-ttl 0 --store ${lib.escapeShellArg cfg.profileCache.url}";
        defaultText = lib.literalMD "`nix path-info --option narinfo-cache-negative-ttl 0 --store <url>`, or `false` without `url`";
        description = ''
          Command given one or more store paths as arguments, succeeding when
          all are in the cache. Used to skip warming cached profiles and
          uploading cached flake inputs; output is discarded.
        '';
        example = ''nix store verify --no-contents --recursive --store "$NIX_CACHE_URL" --trusted-public-keys "$NIX_CACHE_PUBLIC_KEY"'';
      };

      warmup = {
        enable = lib.mkEnableOption "a job building every profile so the cache holds it";
        pipeline = lib.mkOption {
          type = types.str;
          default = "default";
          description = "Pipeline the warmup job is added to.";
        };
        jobName = lib.mkOption {
          type = types.str;
          default = "warm-profile-cache";
          description = "Name of the warmup job that builds profiles.";
        };
        uploadJobName = lib.mkOption {
          type = types.str;
          default = "upload-flake-inputs";
          description = "Name of the job that uploads flake inputs, matrixed over `flakeInputsDirs`.";
        };
        job = lib.mkOption {
          type = types.deferredModule;
          default = { };
          description = ''
            Job module merged into warmup jobs: setup steps (e.g. a step
            block with cache write access, which run before the profile
            steps) and triggers. Every branch it defines also watches
            `profileRegistry.file` and, with `uploadFlakeInputs`, the
            `flake.lock` of each `flakeInputsDirs` entry; add any other
            paths affecting the job. A branch thus no longer runs on every
            push; set its `changes.paths` with `lib.mkForce` to replace these
            defaults.
          '';
          example = lib.literalExpression ''
            {
              steps = [ { block = "nix-setup"; } ];
              branches.main.triggers.onPush = true;
            }
          '';
        };
        uploadFlakeInputs = lib.mkEnableOption ''
          uploading flake inputs to the cache. Inputs are fetched, not built,
          so build-hook uploaders never push them, yet the evaluation
          fallback needs them
        '';
        flakeInputsDirs = lib.mkOption {
          type = types.listOf types.str;
          default = [ "." ];
          description = "Flake directories whose inputs `uploadFlakeInputs` uploads.";
          example = [
            "."
            "./dev"
          ];
        };
        uploadCommand = lib.mkOption {
          type = types.str;
          default = if cfg.profileCache.url == null then "" else "nix copy --to ${cfg.profileCache.url}";
          defaultText = lib.literalExpression ''"nix copy --to ''${profileCache.url}"'';
          description = "Command uploading store paths given as arguments, used for flake inputs.";
          example = "cachix push example";
        };
      };
    };
  };
}
