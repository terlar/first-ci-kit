{
  config,
  lib,
  flake-parts-lib,
  ...
}:

let
  inherit (lib) types;
  inherit (config.first-ci-kit) profileRegistry;

  nixFiles = "(\\.nix$|(^|/)flake\\.lock$)";

  # Plain builtins: no lib inside `nix eval --apply`.
  profileOutPaths = ''
    ps:
    builtins.mapAttrs (_: p: p.outPath) (
      removeAttrs ps (builtins.filter (n: builtins.substring 0 8 n != "profile-") (builtins.attrNames ps))
    )
  '';

  extendHooks =
    {
      config,
      hookModule,
      pkgs,
      ...
    }:
    let
      mkHook =
        {
          name,
          description,
          package,
        }:
        {
          inherit name description package;
          entry = lib.getExe package;
          files = lib.mkDefault nixFiles;
          pass_filenames = false;
        };

      # Build a shell script that evaluates all pipelines in one nix build call
      # by referencing the bundle derivation, then copies each file to its destination.
      writePipelineGenerator =
        {
          backend,
          pipelines,
          actions ? { },
        }:
        pkgs.writeShellApplication {
          name = "generate-${backend}";
          runtimeInputs = [ pkgs.yq-go ];
          text =
            let
              copy = src: outputPath: ''
                mkdir -p "$(dirname ${lib.escapeShellArg outputPath})"
                yq --prettyPrint --output-format yaml "$bundle"/${lib.escapeShellArg src} > ${lib.escapeShellArg outputPath}
              '';
              copyPipeline = name: copy "${name}.yml";
              copyAction = name: copy "actions/${name}/action.yml";
            in
            ''
              bundle="$(nix build --extra-experimental-features 'nix-command flakes' \
                --print-out-paths \
                .#ci-pipelines-${backend}
              )"
            ''
            + lib.concatStrings (lib.mapAttrsToList copyPipeline pipelines)
            + lib.concatStrings (lib.mapAttrsToList copyAction actions);
        };
    in
    {
      options.hooks = {
        first-ci-kit-gen-github-actions = lib.mkOption {
          description = "generate GitHub Actions workflow";
          type = types.submodule {
            imports = [ hookModule ];
            options.settings = {
              pipelines = lib.mkOption {
                type = types.attrsOf types.str;
                default = {
                  default = ".github/workflows/ci.yml";
                };
                description = "Pipeline name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    default = ".github/workflows/ci.yml";
                    nightly = ".github/workflows/nightly.yaml";
                  }
                '';
              };
              actions = lib.mkOption {
                type = types.attrsOf types.str;
                default = { };
                description = "Action name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    greet = ".github/actions/greet/action.yml";
                  }
                '';
              };
            };
          };
        };

        first-ci-kit-gen-gitlab-ci = lib.mkOption {
          description = "generate GitLab CI pipeline";
          type = types.submodule {
            imports = [ hookModule ];
            options.settings = {
              pipelines = lib.mkOption {
                type = types.attrsOf types.str;
                default = {
                  default = ".gitlab-ci.yml";
                };
                description = "Pipeline name to output path mapping.";
                example = lib.literalExpression ''
                  {
                    default = ".gitlab-ci.yml";
                    pr = ".gitlab/ci-pr.yml";
                  }
                '';
              };
            };
          };
        };
      };

      config.hooks = {
        # Validate generated workflows; opt out with `actionlint.enable = false`.
        actionlint.enable = lib.mkDefault config.hooks.first-ci-kit-gen-github-actions.enable;

        first-ci-kit-gen-github-actions = mkHook {
          name = "generate-github-actions";
          description = "generate GitHub Actions workflow";
          package = writePipelineGenerator {
            backend = "github-actions";
            inherit (config.hooks.first-ci-kit-gen-github-actions.settings) pipelines actions;
          };
        };

        first-ci-kit-gen-gitlab-ci = mkHook {
          name = "generate-gitlab-ci";
          description = "generate GitLab CI pipeline";
          package = writePipelineGenerator {
            backend = "gitlab-ci";
            inherit (config.hooks.first-ci-kit-gen-gitlab-ci.settings) pipelines;
          };
        };

        first-ci-kit-profile-registry = mkHook {
          name = "profile-registry";
          description = "record CI profile store paths";
          package = pkgs.writeShellApplication {
            name = "profile-registry";
            runtimeInputs = [ pkgs.yq-go ];
            text = ''
              out=${lib.escapeShellArg profileRegistry.file}
              mkdir -p "$(dirname "$out")"
              tmp="$(mktemp "$out.XXXXXX")"
              trap 'rm -f "$tmp"' EXIT
              nix eval --extra-experimental-features 'nix-command flakes' --json \
                .#packages.${profileRegistry.system} \
                --apply ${lib.escapeShellArg profileOutPaths} \
                | yq --input-format json --output-format json > "$tmp"
              mv "$tmp" "$out"
            '';
          };
        };
      };
    };
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.pre-commit.settings = lib.mkOption {
      type = types.submoduleWith { modules = [ extendHooks ]; };
    };
  };
}
