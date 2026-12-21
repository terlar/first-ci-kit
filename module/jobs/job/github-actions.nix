{
  lib,
  ci-lib,
  name,
  config,
  rootConfig,
  ...
}:

let
  inherit (rootConfig) jobs imageRegistry;
  inherit (rootConfig.github-actions)
    checkoutAction
    defaultRunsOn
    downloadArtifactAction
    transformJobName
    uploadArtifactAction
    ;

  isEnabledJob = name: (jobs.${name}.enable or true) && (jobs.${name}.github-actions.enable or true);
  resolveJobName = name: if jobs ? ${name} then transformJobName name else name;
  changesKey = transformJobName config.changesKey;

  # Only pass change detection to called pipelines that declare the inputs.
  passChanges =
    let
      inherit (config.pipelineCall) pipeline;
      allPipelines = rootConfig._module.args.allPipelines or { };
      called = rootConfig.pipelines.${pipeline} or allPipelines.${pipeline} or null;
    in
    hasChanges && called != null && called.github-actions.changes.enable;

  translatePath =
    s:
    let
      # Include workflow-level env keys (e.g. from pipeline inputs via autoEnvInputs,
      # or manually set by the user) in addition to job-level env keys.
      # Sort longest-first so that e.g. STACK_REGION is replaced before STACK,
      # preventing a shorter name from matching inside a longer one.
      varNames =
        lib.pipe
          [
            config.env
            (rootConfig.github-actions.settings.env or { })
          ]
          [
            (map builtins.attrNames)
            lib.flatten
            lib.lists.unique
            (builtins.sort (a: b: builtins.stringLength a > builtins.stringLength b))
          ];
    in
    builtins.foldl' (
      acc: varName:
      let
        replacement = "\${{ env.${varName} }}";
      in
      builtins.replaceStrings [ "\$${varName}" "\${${varName}}" ] [ replacement replacement ] acc
    ) s varNames;

  nativeStepBlocksEnabled = rootConfig.github-actions.stepBlocks.mode == "native";
  usesNativeStepBlocks = nativeStepBlocksEnabled && lib.any (step: step.block != null) config.steps;

  needs = lib.pipe config.needs [
    (builtins.filter (need: isEnabledJob need.job))
    (map (need: need // { job = resolveJobName need.job; }))
  ];

  needJobs = builtins.catAttrs "job" needs;
  optionalNeedJobs = lib.pipe needs [
    (builtins.filter (need: need.optional))
    (builtins.catAttrs "job")
  ];
  requiredNeedJobs = lib.pipe needs [
    (builtins.filter (need: !need.optional))
    (builtins.catAttrs "job")
  ];

  anyBranch =
    fn:
    lib.pipe config.branches [
      builtins.attrValues
      (builtins.any fn)
    ];

  # A job has changes detection if any of its branch configs have changes.paths set.
  hasChanges = anyBranch (b: b.changes.paths != [ ]);

  variantsHaveChanges = lib.any (v: v.changes != [ ]) (lib.attrValues config.variants);

  # A job is MR-only if it has onMergeRequest branches but no onPush branches.
  # Such jobs need an explicit event_name guard so they don't run on push pipelines.
  onlyOnMergeRequest = anyBranch (b: b.triggers.onMergeRequest) && !anyBranch (b: b.triggers.onPush);

  # Whether always() must be prepended to the if condition.
  needsAlways = optionalNeedJobs != [ ] || config.runAlways;

  conditions = builtins.concatLists [
    (lib.optional onlyOnMergeRequest "github.event_name == 'pull_request'")
    (lib.optional hasChanges "fromJSON(needs.changes.outputs.changes)['${changesKey}'] == true")
    (lib.optional (
      config.pipelineCall != null && config.pipelineCall.github-actions.condition != null
    ) "(${config.pipelineCall.github-actions.condition})")
    (map (
      job: "(needs.${job}.result == 'success' || needs.${job}.result == 'skipped')"
    ) optionalNeedJobs)
    # runAlways: run even on failure, but guard required needs with an allowlist
    # so the job doesn't run when dependencies were skipped or canceled (e.g. on PRs).
    (lib.optionals config.runAlways (
      map (job: "(needs.${job}.result == 'success' || needs.${job}.result == 'failure')") requiredNeedJobs
    ))
  ];
in
{
  config.github-actions = lib.mkMerge [
    {
      needs = lib.mkMerge [
        (lib.mkIf (hasChanges || variantsHaveChanges) [ "changes" ])
        (lib.mkIf (needJobs != [ ]) needJobs)
      ];

      runs-on = lib.mkIf (defaultRunsOn != null) (lib.mkDefault defaultRunsOn);

      container = lib.mkIf (config.image != null && rootConfig.github-actions.images.enable) {
        image = ci-lib.resolveImage rootConfig.github-actions.images.repository imageRegistry config.image;
      };

      steps = lib.mkMerge [
        (lib.mkIf config.checkout.enable (
          lib.mkBefore [
            (lib.foldl' lib.recursiveUpdate { uses = checkoutAction; } [
              (lib.optionalAttrs (config.checkout.fetchDepth != null) {
                "with".fetch-depth = config.checkout.fetchDepth;
              })
              (lib.optionalAttrs (config.checkout.ref != null) {
                "with".ref = translatePath config.checkout.ref;
              })
            ])
          ]
        ))
        (lib.mkIf (config.steps != [ ]) (
          lib.throwIf (usesNativeStepBlocks && !config.checkout.enable)
            "job ${name}: native step blocks need checkout"
            (
              ci-lib.stepBlocks.toGithubSteps {
                blocks = rootConfig.stepBlocks;
                native = nativeStepBlocksEnabled;
              } config.steps
            )
        ))
        (lib.mkAfter (map (command: { run = command; }) config.commands))
      ];
    }

    (lib.mkIf (config.variants != { }) {
      name = lib.mkDefault "${name} (\${{ matrix.variant }})";
      # GitLab and process-compose export matrix vars as env; match that.
      env = lib.genAttrs (ci-lib.variants.varNames config.variants) (
        n: lib.mkDefault (ci-lib.variants.ref n)
      );
      strategy = {
        fail-fast = lib.mkDefault false;
        matrix.include = lib.mapAttrsToList (
          variant: vars:
          vars
          // lib.optionalAttrs variantsHaveChanges {
            changes-key = lib.optionalString (config.variants.${variant}.changes != [ ]) (
              transformJobName "${config.changesKey}-${variant}"
            );
          }
        ) (ci-lib.variants.withVariant config.variants);
      };
      steps = lib.mkOrder 950 (
        lib.concatLists (
          lib.mapAttrsToList (
            variant: v:
            map (step: step // { "if" = ci-lib.variants.andIf "matrix.variant == '${variant}'" step; }) (
              ci-lib.stepBlocks.toGithubSteps {
                blocks = rootConfig.stepBlocks;
                native = nativeStepBlocksEnabled;
              } v.steps
            )
          ) config.variants
        )
      );
    })

    (lib.mkIf (config.env != { }) {
      env = lib.mapAttrs (_: lib.mkDefault) config.env;
    })

    (lib.mkIf (conditions != [ ]) {
      conditions = lib.mkBefore (lib.optional needsAlways "always()" ++ conditions);
    })

    (lib.mkIf (config.artifacts.download != null) {
      steps = lib.mkOrder 600 [
        {
          uses = downloadArtifactAction;
          "with" = lib.mergeAttrsList [
            { inherit (config.artifacts.download) name; }
            (lib.optionalAttrs (config.artifacts.download.path != null) {
              path = translatePath config.artifacts.download.path;
            })
          ];
        }
      ];
    })

    (lib.mkIf (config.artifacts.upload != null && config.artifacts.upload.paths != [ ]) {
      steps = lib.mkOrder 1600 [
        {
          uses = uploadArtifactAction;
          "with" = lib.mergeAttrsList [
            {
              inherit (config.artifacts.upload) name;
              path = builtins.concatStringsSep "\n" (map translatePath config.artifacts.upload.paths);
            }
            (lib.optionalAttrs (config.artifacts.upload.retentionDays != null) {
              retention-days = config.artifacts.upload.retentionDays;
            })
          ];
        }
      ];
    })

    (lib.mkIf (config.pipelineCall != null) (
      lib.mkMerge [
        {
          uses = "./.github/workflows/${config.pipelineCall.pipeline}.yml";
          "with" = lib.mergeAttrsList [
            config.pipelineCall.inputs
            config.pipelineCall."github-actions".extraInputs
            (lib.optionalAttrs passChanges {
              changes = "\${{ needs.changes.outputs.changes }}";
              changes_key = changesKey;
            })
          ];
        }
        (lib.mkIf config.pipelineCall."github-actions".passSecrets { secrets = "inherit"; })
      ]
    ))
  ];
}
