{
  lib,
  ci-lib,
  config,
  rootConfig,
  ...
}:

let
  inherit (rootConfig) imageRegistry jobs;
  inherit (rootConfig.gitlab-ci) defaultStage transformJobName;

  isEnabledJob = name: (jobs.${name}.enable or true) && (jobs.${name}.gitlab-ci.enable or true);
  resolveJobName = name: if jobs ? ${name} then transformJobName name else name;

  needs = lib.pipe config.needs [
    (builtins.filter (need: isEnabledJob need.job))
    (map (need: need // { job = resolveJobName need.job; }))
  ];

  nameLines = id: name: {
    start = "echo -e \"\\e[0Ksection_start:$(date +%s):${id}[collapsed=true]\\r\\e[0K${
      lib.escape [ "\\" "\"" "`" "$" ] name
    }\"";
    end = "echo -e \"\\e[0Ksection_end:$(date +%s):${id}\\r\\e[0K\"";
  };

  stepLines =
    lib.throwIf (rootConfig.gitlab-ci.stepBlocks.mode == "native")
      ''gitlab-ci.stepBlocks.mode = "native" is not supported yet; use "expanded"''
      (
        ci-lib.stepBlocks.toShellLines {
          blocks = rootConfig.stepBlocks;
          inherit nameLines;
          raw = "gitlab-ci";
        } config.steps
      );

  scriptLines = variantLines ++ stepLines ++ config.commands;

  variantLines = lib.concatLists (
    lib.mapAttrsToList (
      variant: v:
      let
        lines = ci-lib.stepBlocks.toShellLines {
          blocks = rootConfig.stepBlocks;
          inherit nameLines;
          raw = "gitlab-ci";
        } v.steps;
      in
      lib.optional (lines != [ ]) ''
        if [ "$variant" = ${lib.escapeShellArg variant} ]; then
        ${lib.concatStringsSep "\n" lines}
        fi''
    ) config.variants
  );

  variantsWithChanges = lib.filterAttrs (_: v: v.changes != [ ]) config.variants;

  # Runs inside the job, so a variant without changes ends early, successfully.
  # Without a usable diff base (new branch, schedule, fetch failure) it does the work.
  variantGuard = ''
    case "$variant" in
    ${
      lib.concatStrings (
        lib.mapAttrsToList (
          variant: v:
          "${lib.escapeShellArg variant}) re=${lib.escapeShellArg (ci-lib.variants.globsToRegex v.changes)} ;;\n"
        ) variantsWithChanges
      )
    }*) re="" ;;
    esac
    base="''${CI_MERGE_REQUEST_DIFF_BASE_SHA:-$CI_COMMIT_BEFORE_SHA}"
    if [ -n "$re" ] && [ -n "$base" ] && [ "''${base#0000000}" = "$base" ] &&
      git fetch --quiet --depth=1 origin "$base" &&
      files=$(git diff --name-only "$base" HEAD) &&
      ! printf '%s\n' "$files" | grep -qE "$re"; then
      echo "No changes for variant $variant, skipping."
      exit 0
    fi'';
in
{
  config.gitlab-ci = {
    enable = lib.mkIf (config.pipelineCall != null) (lib.mkForce false);
    stage = lib.mkIf (defaultStage != null) (lib.mkDefault defaultStage);
    needs = lib.mkIf (needs != [ ]) needs;
    when = lib.mkIf config.runAlways (lib.mkDefault "always");

    image = lib.mkIf (config.image != null && rootConfig.gitlab-ci.images.enable) (
      ci-lib.resolveImage rootConfig.gitlab-ci.images.repository imageRegistry config.image
    );

    rules =
      let
        augmentedBranches = ci-lib.gitlab-ci.augmentBranchesWithTriggers {
          inherit (config) branches triggers;
          inherit jobs;
        };
        inherit (ci-lib.gitlab-ci.mkBranchRules augmentedBranches) allRules;
      in
      # pipelineCall jobs are suppressed from GitLab CI rendering; branch rules
      # are forwarded via rulesInput/pushRulesInput instead, so we do not append
      # them here to keep job.gitlab-ci.rules to jobDefaults guard rules only.
      lib.mkIf (config.pipelineCall == null && allRules != [ ]) (lib.mkAfter allRules);

    variables = lib.mkMerge [
      (lib.mkIf (config.env != { }) (lib.mapAttrs (_: lib.mkDefault) config.env))
      (lib.mkIf (!config.checkout.enable) {
        GIT_CHECKOUT = "false";
      })
      (lib.mkIf (config.checkout.fetchDepth != null) {
        GIT_DEPTH = toString config.checkout.fetchDepth;
      })
      (lib.mkIf rootConfig.autoEnvInputs (
        lib.mapAttrs' (name: _: {
          name = lib.strings.toUpper name;
          value = "$[[ inputs.${name} ]]";
        }) rootConfig.inputs
      ))
    ];

    script = lib.mkIf (scriptLines != [ ]) scriptLines;

    parallel = lib.mkIf (config.variants != { }) {
      matrix = lib.mapAttrsToList (_: lib.mapAttrs (_: value: [ value ])) (
        ci-lib.variants.withVariant config.variants
      );
    };

    # A GitLab pipeline is bound to a single ref for every job, so there is
    # no native per-job override. Re-point the already-cloned working copy
    # at the requested ref before the job's own before_script/script run.
    # Double quotes (not escapeShellArg) so `$VAR` refs expand at runtime;
    # an empty ref is a no-op, matching actions/checkout.
    before_script = lib.mkMerge [
      (lib.mkIf (config.checkout.enable && variantsWithChanges != { }) (lib.mkOrder 400 [ variantGuard ]))
      (lib.mkIf (config.checkout.enable && config.checkout.ref != null) (
        let
          ref = "\"${lib.escape [ "\\" "\"" "`" ] config.checkout.ref}\"";
          depth = lib.optionalString (
            config.checkout.fetchDepth != null && config.checkout.fetchDepth != 0
          ) " --depth=${toString config.checkout.fetchDepth}";
        in
        lib.mkBefore [
          "if [ -n ${ref} ]; then git fetch origin ${ref}${depth} && git checkout FETCH_HEAD; fi"
        ]
      ))
    ];

    artifacts = lib.mkIf (config.artifacts.upload != null) (
      lib.mkDefault (
        let
          inherit (config.artifacts) upload;
          effectiveExpireIn =
            if upload.gitlab-ci.expire_in != null then
              upload.gitlab-ci.expire_in
            else if upload.retentionDays != null then
              "${toString upload.retentionDays} days"
            else
              null;
        in
        lib.mkMerge [
          { public = false; }
          (lib.mkIf (upload.paths != [ ]) { inherit (upload) paths; })
          (lib.mkIf (effectiveExpireIn != null) { expire_in = effectiveExpireIn; })
          (lib.mkIf (upload.gitlab-ci.reports != null) { inherit (upload.gitlab-ci) reports; })
        ]
      )
    );
  };
}
