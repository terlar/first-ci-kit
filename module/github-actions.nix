{
  lib,
  config,
  ci-lib,
  ...
}:

let
  inherit (lib) types;

  enabledJobs = lib.filterAttrs (_: job: job.enable && job.github-actions.enable) config.jobs;

  usedStepBlockNames = ci-lib.stepBlocks.usedBlocks { blocks = config.stepBlocks; } (
    lib.concatMap (job: job.steps) (builtins.attrValues enabledJobs)
  );

  resolveBranchKey = key: if key == "default" then config.github-actions.defaultBranch else key;

  pushBranches = lib.pipe enabledJobs [
    builtins.attrValues
    (lib.concatMap (job: lib.attrNames (lib.filterAttrs (_: b: b.triggers.onPush) job.branches)))
    (map resolveBranchKey)
    lib.unique
  ];

  pullRequestBranches = lib.pipe enabledJobs [
    builtins.attrValues
    (lib.concatMap (
      job: lib.attrNames (lib.filterAttrs (_: b: b.triggers.onMergeRequest) job.branches)
    ))
    (map resolveBranchKey)
    lib.unique
  ];

  extraChangePaths = lib.concatLists (lib.attrValues config.github-actions.changes.extraPaths);

  jobChangePathsFor =
    eventPred:
    lib.pipe enabledJobs [
      builtins.attrValues
      (lib.concatMap (
        job:
        lib.concatMap (b: b.changes.paths) (lib.attrValues (lib.filterAttrs (_: eventPred) job.branches))
      ))
    ];

  pushPaths = lib.naturalSort (
    lib.unique (
      jobChangePathsFor (b: b.triggers.onPush)
      ++ extraChangePaths
      ++ config.github-actions.pathTriggers.extraPaths
    )
  );

  pullRequestPaths = lib.naturalSort (
    lib.unique (
      jobChangePathsFor (b: b.triggers.onMergeRequest)
      ++ extraChangePaths
      ++ config.github-actions.pathTriggers.extraPaths
    )
  );

  renderInput =
    _name: input:
    lib.mergeAttrsList [
      { inherit (input) type; }
      (lib.optionalAttrs input.required { required = true; })
      (lib.optionalAttrs (input.default != null) { inherit (input) default; })
      (lib.optionalAttrs (input.description != "") { inherit (input) description; })
      (lib.optionalAttrs (input.options != [ ]) { inherit (input) options; })
    ];

  renderOutput =
    _name: output:
    lib.mergeAttrsList [
      { inherit (output) value; }
      (lib.optionalAttrs (output.description != "") { inherit (output) description; })
    ];

  workflowCall = lib.mergeAttrsList [
    (lib.optionalAttrs (config.inputs != { }) { inputs = lib.mapAttrs renderInput config.inputs; })
    (lib.optionalAttrs (config.outputs != { }) {
      outputs = lib.mapAttrs renderOutput config.outputs;
    })
  ];
in
{
  imports = [
    (lib.mkRenamedOptionModule
      [ "github-actions" "checkoutAction" ]
      [ "github-actions" "actionRegistry" "checkout" ]
    )
    (lib.mkRenamedOptionModule
      [ "github-actions" "uploadArtifactAction" ]
      [ "github-actions" "actionRegistry" "upload-artifact" ]
    )
    (lib.mkRenamedOptionModule
      [ "github-actions" "downloadArtifactAction" ]
      [ "github-actions" "actionRegistry" "download-artifact" ]
    )
  ];

  options.github-actions = {
    generate = lib.mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to generate a GitHub Actions workflow file for this pipeline.
        Set to `false` to opt out of file generation (e.g. for pipelines that
        only target another backend such as GitLab CI).
      '';
    };

    images = {
      enable = lib.mkEnableOption "job images for GitHub Actions" // {
        default = true;
      };

      repository = lib.mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          Base repository prefixed to relative {option}`imageRegistry` entries
          when rendering GitHub Actions output. Only images resolved through
          {option}`imageRegistry` are affected; an entry is considered relative
          when it contains no `/`, entries containing a `/` are used as-is.
          Job image references that are not registry keys are never prefixed.
        '';
        example = "ghcr.io/org";
      };
    };

    settings = lib.mkOption {
      type = config.types.yamlType;
      default = { };
      description = "Configuration written for job to {file}`workflow.yml`.";
      example = lib.literalExpression ''
        {
          name = "CI";
          on = [ "push" ];
          env.DAY_OF_WEEK = "Monday";
        }
      '';
    };

    defaultRunsOn = lib.mkOption {
      type = with types; nullOr (either str (listOf str));
      default = null;
      description = "The default runs-on to use for jobs";
    };

    transformJobName = lib.mkOption {
      type = types.functionTo types.str;
      default = lib.id;
      description = "A function to transform job names";
    };

    actionRegistry = lib.mkOption {
      type = types.attrsOf types.str;
      default = { };
      defaultText = lib.literalExpression ''
        {
          checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
          upload-artifact = "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9"; # v7
          download-artifact = "actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333"; # v8
        }
      '';
      description = ''
        Pinned action references (`owner/repo@ref`), keyed by name, for use
        as `uses = config.github-actions.actionRegistry.<name>`. Pin to a
        commit SHA with a trailing version comment (`"owner/repo@<sha>"; # vX`)
        to let Renovate keep it current.

        `checkout`, `upload-artifact` and `download-artifact` are used by the
        generated checkout and artifact steps. Setting one keeps the other
        defaults.
      '';
      example = lib.literalExpression ''
        {
          checkout = "actions/checkout@<sha>"; # v7
          github-script = "actions/github-script@<sha>"; # v9
        }
      '';
    };

    defaultBranch = lib.mkOption {
      type = types.str;
      default = "main";
      description = ''
        The name of the default branch. Used to resolve the special `"default"`
        branch key in `job.branches` when auto-populating
        `on.push.branches` and `on.pull_request.branches`.
      '';
      example = "master";
    };

    autoTriggers = {
      enable =
        lib.mkEnableOption ''
          auto-population of `on.push.branches` / `on.pull_request.branches`
          from the union of every enabled job's own `branches.*.triggers`.
          Disable this for pipelines that should only ever run on other
          triggers (e.g. `schedule`, `workflow_dispatch`) regardless of what
          any individual job's branch triggers say — for example a
          release-automation pipeline built from jobs that are shared with,
          and also need their push/pull_request triggers for, a separate
          main CI pipeline.
        ''
        // {
          default = true;
        };

      pullRequest = {
        enable =
          lib.mkEnableOption ''
            `on.pull_request` triggers (branches and paths) being emitted at
            all. Defaults to `true`. Disable this for a repo whose service
            workflows should stop triggering on `pull_request` entirely,
            while leaving `on.push` unaffected.
          ''
          // {
            default = true;
          };
      };
    };

    pathTriggers = {
      enable = lib.mkEnableOption ''
        auto-population of `on.push.paths` / `on.pull_request.paths` from the
        union of every enabled job's own `branches.*.changes.paths`,
        `changes.extraPaths`, and `pathTriggers.extraPaths`. Only applied
        when `autoTriggers` enables the event and it has branches from
        `branches.*.triggers`.

        This is a workflow-level filter: GitHub skips the run before jobs
        start, so enable it only when every job triggered by the event should
        be skipped when its paths are unchanged. Skipped workflows also leave
        required status checks pending. It is independent from the `changes`
        job, which gates jobs inside a run. Use `pathTriggers.extraPaths` for
        workflow-only filtering; use job `branches.*.changes.paths` when you
        also want per-job change detection.
      '';

      extraPaths = lib.mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = ''
          Extra path patterns to fold into the auto-generated
          `on.push.paths` / `on.pull_request.paths` filters, alongside every
          enabled job's own `branches.*.changes.paths`.
        '';
        example = [ "flake.lock" ];
      };
    };

    changes = {
      enable = lib.mkEnableOption ''
        auto-injection of `changes` and `changes_key` string inputs into this
        pipeline's `on.workflow_call.inputs`. Calling jobs with change detection
        (`branches.*.changes.paths`) pass these inputs only to pipelines with
        this enabled; otherwise the caller's `if` alone gates the call
      '';

      extraPaths = lib.mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = { };
        description = ''
          Extra entries to fold into the auto-generated `changes` job's path
          filter, keyed by an arbitrary name rather than a real job. Useful
          when a step needs to react to "did path X change" (e.g. via
          `fromJSON(needs.changes.outputs.changes)['name']` in a step-level
          `if:`) without that name corresponding to an actual job that should
          run or appear in the workflow graph.
        '';
        example = lib.literalExpression ''
          {
            docs-changed = [ "docs/**" "README.md" ];
          }
        '';
      };

      mode = lib.mkOption {
        type = types.enum [
          "expanded"
          "native"
        ];
        default = "expanded";
        description = ''
          How the change detection step of the auto-generated `changes` job is
          rendered. `"expanded"` inlines the detection script into the
          workflow. `"native"` calls a generated composite action under
          `./.github/actions/first-ci-kit-changes` instead, so the script is
          written once rather than into every workflow.
        '';
        example = "native";
      };
    };

    forceRunAll = {
      enable =
        lib.mkEnableOption ''
          auto-injection of a `force_run_all` boolean input and a `workflow_dispatch`
          trigger into the generated workflow. When the input is set to `true` at
          runtime, change detection is skipped and all jobs are treated as affected.
          Enabled by default whenever the auto-generated `changes` job is present.
        ''
        // {
          default = true;
        };

      inputName = lib.mkOption {
        type = types.str;
        default = "force_run_all";
        description = "Name of the generated `workflow_dispatch` / `workflow_call` input.";
        example = "run_all";
      };
    };

    changesFetchDepth = lib.mkOption {
      type = types.int;
      default = 0;
      description = ''
        `fetch-depth` passed to the checkout action in the auto-generated
        `changes` job. Defaults to `0` (full history) because the change
        detection script compares arbitrary commits and requires the full
        git history to be available.
      '';
      example = 50;
    };

    summaryJob = {
      enable = lib.mkEnableOption "workflow summary job that runs last and links to all non-skipped jobs";

      name = lib.mkOption {
        type = types.str;
        default = "summary";
        description = "Key name for the generated summary job.";
        example = "workflow-summary";
      };

      runsOn = lib.mkOption {
        type = with types; nullOr (either str (listOf str));
        default = null;
        description = ''
          `runs-on` for the summary job. Falls back to
          `github-actions.defaultRunsOn` when `null`.
        '';
        example = "ubuntu-latest";
      };
    };

    stepBlocks = {
      mode = lib.mkOption {
        type = types.enum [
          "expanded"
          "native"
        ];
        default = "expanded";
        description = ''
          How block steps (`{ block = "<name>"; }`) are rendered.
          `"expanded"` inlines the block's steps into the job.
          `"native"` renders a call to a generated composite action under
          `./.github/actions/<name>`, requiring `checkout.enable` on jobs
          that use a block.
        '';
        example = "native";
      };
    };

    file = lib.mkOption {
      internal = true;
      type = types.package;
      default = lib.pipe config.github-actions.settings [
        builtins.toJSON
        (builtins.toFile "workflow.yml")
      ];
      description = "Package of the workflow.yml";
    };

    compositeActions = lib.mkOption {
      internal = true;
      type = types.attrsOf types.attrs;
      default = { };
      description = "Generated composite action.yml attrs, keyed by action name.";
    };

    actionFiles = lib.mkOption {
      internal = true;
      type = types.attrsOf types.package;
      default = lib.mapAttrs (
        _: a: builtins.toFile "action.yml" (builtins.toJSON a)
      ) config.github-actions.compositeActions;
      description = "Package per generated composite action.yml.";
    };
  };

  config = lib.mkMerge [
    {
      github-actions.actionRegistry = lib.mapAttrs (_: lib.mkDefault) {
        checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
        upload-artifact = "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9"; # v7
        download-artifact = "actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333"; # v8
      };
    }
    (lib.mkIf (config.github-actions.stepBlocks.mode == "native") {
      github-actions.compositeActions = lib.genAttrs usedStepBlockNames (
        ci-lib.stepBlocks.toGithubAction { blocks = config.stepBlocks; }
      );
    })
    (lib.mkIf config.github-actions.changes.enable {
      github-actions.settings.on.workflow_call.inputs = {
        changes = {
          type = "string";
          description = "Change detection JSON passed from the calling workflow.";
        };
        changes_key = {
          type = "string";
          description = "Key identifying this job in the change detection map.";
        };
      };
    })
    (lib.mkIf (config.github-actions.autoTriggers.enable && pushBranches != [ ]) {
      github-actions.settings.on.push.branches = lib.mkDefault pushBranches;
    })
    (lib.mkIf (
      config.github-actions.autoTriggers.enable
      && config.github-actions.autoTriggers.pullRequest.enable
      && pullRequestBranches != [ ]
    ) { github-actions.settings.on.pull_request.branches = lib.mkDefault pullRequestBranches; })
    (lib.mkIf (
      config.github-actions.pathTriggers.enable
      && config.github-actions.autoTriggers.enable
      && pushBranches != [ ]
      && pushPaths != [ ]
    ) { github-actions.settings.on.push.paths = lib.mkDefault pushPaths; })
    (lib.mkIf (
      config.github-actions.pathTriggers.enable
      && config.github-actions.autoTriggers.pullRequest.enable
      && pullRequestBranches != [ ]
      && pullRequestPaths != [ ]
    ) { github-actions.settings.on.pull_request.paths = lib.mkDefault pullRequestPaths; })
    (lib.mkIf (workflowCall != { }) {
      github-actions.settings.on.workflow_call = workflowCall;
    })
    (lib.mkIf (config.autoEnvInputs && config.inputs != { }) {
      github-actions.settings.env = lib.mapAttrs' (name: _: {
        name = lib.strings.toUpper name;
        value = "\${{ inputs.${name} }}";
      }) config.inputs;
    })
    (lib.mkIf (config.env != { }) {
      github-actions.settings.env = lib.mapAttrs (_: lib.mkDefault) config.env;
    })
  ];
}
