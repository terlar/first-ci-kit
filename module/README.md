## Top-level

Options set under `first-ci-kit` in the flake-parts module. Each
`pipelines.<name>` entry accepts the per-pipeline options below.

## first-ci-kit\.actionRegistry

Pinned action references (` owner/repo@ref `), keyed by name, including
the built-in ` checkout ` and artifact defaults\. Every pipeline inherits
these entries as ` github-actions.actionRegistry `, so ` pipelineDefaults `
and per-pipeline settings still override them\.

Read pins for top-level ` stepBlocks ` from here\. A native step block
renders to one shared composite action, so a block’s pins must not
differ between pipelines\.



*Type:*
attribute set of string



*Default:*

```nix
{
  checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7
  upload-artifact = "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9"; # v7
  download-artifact = "actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333"; # v8
}

```



*Example:*

```nix
{
  github-script = "actions/github-script@<sha>"; # v9
}

```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.componentPipelines



Fan out one top-level pipeline per component found by stack discovery\.
Each pipeline has ` stackDiscovery.includeComponents = [ component ] `\.



*Type:*
lazy attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.componentPipelines\.\<name>\.module



Pipeline module imported into every generated pipeline\. The
component name is available as the ` component ` module argument\.



*Type:*
module



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.componentPipelines\.\<name>\.name



Pipeline name for a component\.



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
component: "${prefix}-${component}"
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.componentPipelines\.\<name>\.stackDiscovery



` stackDiscovery ` settings used both to list components and in
each generated pipeline\. ` stackName ` must be set\.



*Type:*
attribute set



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.pipelineDefaults



Module merged into every top-level pipeline and its child pipelines\.
Use for shared settings such as ` github-actions.defaultRunsOn ` or
` github-actions.actionRegistry.checkout `\.

Values are merged as normal module definitions\. If a pipeline sets the
same option at normal priority, use ` lib.mkForce ` in the pipeline or
` lib.mkDefault ` in ` pipelineDefaults `\.



*Type:*
module



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  github-actions = {
    defaultRunsOn = "ubuntu-latest";
    actionRegistry.checkout = "actions/checkout@<sha>"; # vX
    stepBlocks.mode = "native";
  };
}

```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.pipelineModule



Module that makes up every top-level pipeline: the per-pipeline
options, ` pipelineDefaults `, the ` stepBlocks `, and the ` allPipelines `
and ` profiles ` module arguments\. Import it to evaluate a pipeline
module on its own, e\.g\. in tests, with the same context it gets
under ` pipelines `\.

The option is read-only: extend it by importing it next to your own
modules, not by setting it\. Outside ` pipelines ` the ` name ` module
argument defaults to ` "<name>" `; set ` _module.args.name ` when anything
depends on it, such as ` gitlab-ci.templatePath `\.



*Type:*
module *(read only)*



*Example:*

```nix
(lib.evalModules {
  modules = [
    config.first-ci-kit.pipelineModule
    ./my-pipeline.nix
  ];
}).config

```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.pipelines



Top-level pipelines\. Each entry accepts every per-pipeline option and
renders to its own CI file (e\.g\. ` .github/workflows/<name>.yml `)\.



*Type:*
lazy attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.profileCache\.checkCommand



Command given one or more store paths as arguments, succeeding when
all are in the cache\. Used to skip warming cached profiles; output is
discarded\.



*Type:*
string



*Default:*
` nix path-info --option narinfo-cache-negative-ttl 0 --store <url> `, or ` false ` without ` url `



*Example:*

```nix
"nix store verify --no-contents --recursive --store \"$NIX_CACHE_URL\" --trusted-public-keys \"$NIX_CACHE_PUBLIC_KEY\""
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.url



Binary cache URL queried by the default ` checkCommand `\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"https://example.cachix.org"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.enable



Whether to enable a job building every profile so the cache holds it\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.flakeInputsDirs



Flake directories whose inputs ` uploadFlakeInputs ` uploads\.



*Type:*
list of string



*Default:*

```nix
[
  "."
]
```



*Example:*

```nix
[
  "."
  "./dev"
]
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.job



Job module merged into warmup jobs: setup steps (e\.g\. a step
block with cache write access, which run before the profile
steps) and triggers\. Every branch it defines also watches
` profileRegistry.file ` and, with ` uploadFlakeInputs `, the
` flake.lock ` of each ` flakeInputsDirs ` entry; add any other
paths affecting the job\. A branch thus no longer runs on every
push; set its ` changes.paths ` with ` lib.mkForce ` to replace these
defaults\.



*Type:*
module



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  steps = [ { block = "nix-setup"; } ];
  branches.main.triggers.onPush = true;
}

```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.jobName



Name of the warmup job that builds profiles\.



*Type:*
string



*Default:*

```nix
"warm-profile-cache"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.pipeline



Pipeline the warmup job is added to\.



*Type:*
string



*Default:*

```nix
"default"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.uploadCommand



Command uploading store paths given as arguments, used for flake inputs\.



*Type:*
string



*Default:*

```nix
"nix copy --to ${profileCache.url}"
```



*Example:*

```nix
"cachix push example"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.uploadFlakeInputs



Whether to enable uploading flake inputs to the cache\. Inputs are fetched, not built,
so build-hook uploaders never push them, yet the evaluation
fallback needs them
\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileCache\.warmup\.uploadJobName



Name of the job that uploads flake inputs, matrixed over ` flakeInputsDirs `\.



*Type:*
string



*Default:*

```nix
"upload-flake-inputs"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileRegistry\.file



Registry file mapping ` profile-<name> ` to its store path, relative to the repository root\.



*Type:*
string



*Default:*

```nix
"profile-registry.json"
```



*Example:*

```nix
"ci/profile-registry.json"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profileRegistry\.system



System whose profile store paths are recorded in the registry (the CI runners’ system)\.



*Type:*
string



*Default:*

```nix
"x86_64-linux"
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profiles



CI profiles: named sets of tools that jobs put on ` PATH ` from a
prebuilt store path instead of evaluating the flake\. Each becomes
` packages.profile-<name> ` (a ` buildEnv ` of ` /bin `)\. Jobs select one
with ` profile `; the store paths are recorded in
` profileRegistry.file ` by the ` first-ci-kit-profile-registry ` hook\.

Pipeline modules receive them as the ` profiles ` module argument, so
they can derive configuration such as jobSets from the profile names\.
Use only the names there: applying ` packages ` while rendering would
require nixpkgs\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.profiles\.\<name>\.packages



Packages included in the profile, selected from nixpkgs merged
with the flake’s own ` packages `\.



*Type:*
function that evaluates to a(n) list of package



*Example:*

```nix
ps: [ ps.renovate ps.nix-update ]
```

*Declared by:*
 - [top-level/profiles/interface\.nix](top-level/profiles/interface.nix)



## first-ci-kit\.stepBlocks



Named, reusable groups of backend-neutral steps with declared inputs\.
Every top-level pipeline inherits these entries (overridable per pipeline)\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.description



Used for the composite action description\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.inputs



Declared inputs for this block\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.inputs\.\<name>\.default



Default value\. ` null ` means the input is required\.



*Type:*
null or string or boolean or signed integer



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.inputs\.\<name>\.description



Input description\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps



Function from ` { inputs } ` to a list of steps\.



*Type:*
function that evaluates to a(n) list of (submodule)

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.block



Name of a stepBlocks entry to use\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.env



Environment variables for this step\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.github-actions



Raw GitHub Actions step attrs, merged over the rendered step for ` run `/` block ` (native mode); a GitHub-only step on its own\.



*Type:*
null or (attribute set of anything)



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.gitlab-ci



GitLab script lines for a GitLab-only step; ignored when ` run ` or ` block ` is set\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.inputs



Inputs passed to the block\. Only valid together with ` block `\.



*Type:*
attribute set of (string or boolean or signed integer)



*Default:*

```nix
{ }
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.name



Optional display name for the step\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## first-ci-kit\.stepBlocks\.\<name>\.steps\.\<function body>\.\*\.run



Shell command to run\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [top-level/interface\.nix](top-level/interface.nix)



## Pipeline

## autoEnvInputs

When true and inputs are declared, automatically inject each input as an
uppercased environment variable available to all jobs\.

GitHub Actions: adds ` env: ` at workflow level mapping e\.g\. SERVICE to
` ${{ inputs.service }} `\.

GitLab CI: adds ` variables: ` at pipeline level mapping e\.g\. SERVICE to
` $[[ inputs.service ]] `\.

Set to false to opt out and manage env/variables manually\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [interface\.nix](interface.nix)



## defaultJobFactory



Default factory name used for stacks that do not set ` jobFactory `\.
When both are null, an error is thrown at evaluation time\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"tofu-component"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## env



Environment variables set for all backends at the pipeline level\.
Merged into GitHub Actions workflow-level ` env: ` and GitLab CI
pipeline-level ` variables: `\. Backend-specific settings
(` github-actions.settings.env ` and ` gitlab-ci.settings.variables `)
take precedence\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  NIX_CACHE_URL = "s3://example-cache?region=eu-west-1";
}

```

*Declared by:*
 - [interface\.nix](interface.nix)



## formatJobName



Function from a list of name parts to a job name string\. Used by the
stacks module when constructing job and jobSet names, and passed to
factory functions as ` formatJobName ` so factories can use the same
convention\.

Defaults to joining parts with underscores, e\.g\.
` ["app" "api" "dev"] ` → ` "app_api_dev" `\.



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
lib.concatStringsSep "_"
```

*Declared by:*
 - [interface\.nix](interface.nix)



## github-actions\.actionRegistry



Pinned action references (` owner/repo@ref `), keyed by name, for use
as ` uses = config.github-actions.actionRegistry.<name> `\. Pin to a
commit SHA with a trailing version comment (` "owner/repo@<sha>"; # vX `)
to let Renovate keep it current\.

` checkout `, ` upload-artifact ` and ` download-artifact ` are used by the
generated checkout and artifact steps\. Entries are inherited from
` first-ci-kit.actionRegistry `; setting one here keeps the others\.



*Type:*
attribute set of string



*Default:*
inherited from ` first-ci-kit.actionRegistry `



*Example:*

```nix
{
  checkout = "actions/checkout@<sha>"; # v7
  github-script = "actions/github-script@<sha>"; # v9
}

```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.autoTriggers\.enable



Whether to enable auto-population of ` on.push.branches ` / ` on.pull_request.branches `
from the union of every enabled job’s own ` branches.*.triggers `\.
Disable this for pipelines that should only ever run on other
triggers (e\.g\. ` schedule `, ` workflow_dispatch `) regardless of what
any individual job’s branch triggers say — for example a
release-automation pipeline built from jobs that are shared with,
and also need their push/pull_request triggers for, a separate
main CI pipeline\.
\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.autoTriggers\.pullRequest\.enable



Whether to enable ` on.pull_request ` triggers (branches and paths) being emitted at
all\. Defaults to ` true `\. Disable this for a repo whose service
workflows should stop triggering on ` pull_request ` entirely,
while leaving ` on.push ` unaffected\.
\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.changes\.enable



Whether to enable auto-injection of ` changes ` and ` changes_key ` string inputs into this
pipeline’s ` on.workflow_call.inputs `\. Calling jobs with change detection
(` branches.*.changes.paths `) pass these inputs only to pipelines with
this enabled; otherwise the caller’s ` if ` alone gates the call
\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.changes\.extraPaths



Extra entries to fold into the auto-generated ` changes ` job’s path
filter, keyed by an arbitrary name rather than a real job\. Useful
when a step needs to react to “did path X change” (e\.g\. via
` fromJSON(needs.changes.outputs.changes)['name'] ` in a step-level
` if: `) without that name corresponding to an actual job that should
run or appear in the workflow graph\.



*Type:*
attribute set of list of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  docs-changed = [ "docs/**" "README.md" ];
}

```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.changes\.mode



How the change detection step of the auto-generated ` changes ` job is
rendered\. ` "expanded" ` inlines the detection script into the
workflow\. ` "native" ` calls a generated composite action under
` ./.github/actions/first-ci-kit-changes ` instead, so the script is
written once rather than into every workflow\.



*Type:*
one of “expanded”, “native”



*Default:*

```nix
"expanded"
```



*Example:*

```nix
"native"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.changesFetchDepth



` fetch-depth ` passed to the checkout action in the auto-generated
` changes ` job\. Defaults to ` 0 ` (full history) because the change
detection script compares arbitrary commits and requires the full
git history to be available\.



*Type:*
signed integer



*Default:*

```nix
0
```



*Example:*

```nix
50
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.defaultBranch



The name of the default branch\. Used to resolve the special ` "default" `
branch key in ` job.branches ` when auto-populating
` on.push.branches ` and ` on.pull_request.branches `\.



*Type:*
string



*Default:*

```nix
"main"
```



*Example:*

```nix
"master"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.defaultRunsOn



The default runs-on to use for jobs



*Type:*
null or string or list of string



*Default:*

```nix
null
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.forceRunAll\.enable



Whether to enable auto-injection of a ` force_run_all ` boolean input and a ` workflow_dispatch `
trigger into the generated workflow\. When the input is set to ` true ` at
runtime, change detection is skipped and all jobs are treated as affected\.
Enabled by default whenever the auto-generated ` changes ` job is present\.
\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.forceRunAll\.inputName



Name of the generated ` workflow_dispatch ` / ` workflow_call ` input\.



*Type:*
string



*Default:*

```nix
"force_run_all"
```



*Example:*

```nix
"run_all"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.generate



Whether to generate a GitHub Actions workflow file for this pipeline\.
Set to ` false ` to opt out of file generation (e\.g\. for pipelines that
only target another backend such as GitLab CI)\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.images\.enable



Whether to enable job images for GitHub Actions\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.images\.repository



Base repository prefixed to relative ` imageRegistry ` entries
when rendering GitHub Actions output\. Only images resolved through
` imageRegistry ` are affected; an entry is considered relative
when it contains no ` / `, entries containing a ` / ` are used as-is\.
Job image references that are not registry keys are never prefixed\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"ghcr.io/org"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.pathTriggers\.enable



Whether to enable auto-population of ` on.push.paths ` / ` on.pull_request.paths ` from the
union of every enabled job’s own ` branches.*.changes.paths `,
` changes.extraPaths `, and ` pathTriggers.extraPaths `\. Only applied
when ` autoTriggers ` enables the event and it has branches from
` branches.*.triggers `\.

This is a workflow-level filter: GitHub skips the run before jobs
start, so enable it only when every job triggered by the event should
be skipped when its paths are unchanged\. Skipped workflows also leave
required status checks pending\. It is independent from the ` changes `
job, which gates jobs inside a run\. Use ` pathTriggers.extraPaths ` for
workflow-only filtering; use job ` branches.*.changes.paths ` when you
also want per-job change detection\.
\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.pathTriggers\.extraPaths



Extra path patterns to fold into the auto-generated
` on.push.paths ` / ` on.pull_request.paths ` filters, alongside every
enabled job’s own ` branches.*.changes.paths `\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "flake.lock"
]
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.settings



Configuration written for job to ` workflow.yml `\.



*Type:*
YAML value



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  name = "CI";
  on = [ "push" ];
  env.DAY_OF_WEEK = "Monday";
}

```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.stepBlocks\.mode



How block steps (` { block = "<name>"; } `) are rendered\.
` "expanded" ` inlines the block’s steps into the job\.
` "native" ` renders a call to a generated composite action under
` ./.github/actions/<name> `, requiring ` checkout.enable ` on jobs
that use a block\.



*Type:*
one of “expanded”, “native”



*Default:*

```nix
"expanded"
```



*Example:*

```nix
"native"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.summaryJob\.enable



Whether to enable workflow summary job that runs last and links to all non-skipped jobs\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.summaryJob\.name



Key name for the generated summary job\.



*Type:*
string



*Default:*

```nix
"summary"
```



*Example:*

```nix
"workflow-summary"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.summaryJob\.runsOn



` runs-on ` for the summary job\. Falls back to
` github-actions.defaultRunsOn ` when ` null `\.



*Type:*
null or string or list of string



*Default:*

```nix
null
```



*Example:*

```nix
"ubuntu-latest"
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## github-actions\.transformJobName



A function to transform job names



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
<function>
```

*Declared by:*
 - [github-actions\.nix](github-actions.nix)



## gitlab-ci\.defaultStage



The default stage to use for jobs



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.generate



Whether to generate a GitLab CI pipeline file for this pipeline\.
Set to ` false ` to opt out of file generation (e\.g\. for pipelines that
only target another backend such as GitHub Actions)\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.images\.enable



Whether to enable job images for GitLab CI\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.images\.repository



Base repository prefixed to relative ` imageRegistry ` entries
when rendering GitLab CI output\. Only images resolved through
` imageRegistry ` are affected; an entry is considered relative
when it contains no ` / `, entries containing a ` / ` are used as-is\.
Job image references that are not registry keys are never prefixed\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"registry.example.com/team"
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.inlinePipelineCalls



When true, pipelineCall jobs are expanded directly into the parent
pipeline’s job list instead of emitting ` include: ` entries\. All
` $[[ inputs.X ]] ` placeholders in job names, string fields, and rule
arrays are substituted with the resolved input values at Nix evaluation
time\.

Use this to stay within GitLab’s 150 nested-includes limit when a
pipeline has many service/deployment pipelineCall entries\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.inputs



Define inputs for the CI/CD configuration\.
This will be added as a separate YAML document at the top of the ` pipeline.yml `\.



*Type:*
YAML value



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  website = {};
  user.default = "test-user";
  flags.default = "";
}

```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.settings



Configuration written for job to ` pipeline.yml `\.



*Type:*
YAML value



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  image = "ubuntu";
  stages = [ "validate" "test" "build" "deploy" ];
  default.tags = [ "gke-runner" ];
}

```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.stepBlocks\.mode



How block steps (` { block = "<name>"; } `) are rendered\.
` "expanded" ` inlines the block’s steps into the job script\.
` "native" ` is not supported yet\.



*Type:*
one of “expanded”, “native”



*Default:*

```nix
"expanded"
```



*Example:*

```nix
"expanded"
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.templatePath



Local path to the GitLab CI component template for this pipeline (e\.g\.
“gitlab-templates/profile-tofu/template\.yml”)\. When set, jobs that call
this pipeline via ` pipelineCall ` will emit an ` include: ` entry pointing
to this path\. Defaults to ` "${gitlab-ci.templatesPath}/${name}/template.yml" `
when the pipeline name is known (i\.e\. set via ` flake-module.nix `)\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.templatesPath



Base directory under which GitLab CI component templates are stored\.
Used as the prefix when deriving the default ` templatePath ` for each
pipeline: ` "${templatesPath}/${name}/template.yml" `\.



*Type:*
string



*Default:*

```nix
"gitlab-templates"
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## gitlab-ci\.transformJobName



A function to transform job names



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
<function>
```

*Declared by:*
 - [gitlab-ci\.nix](gitlab-ci.nix)



## imageRegistry



Named map of container image references\. Jobs can reference entries
here (e\.g\. ` config.imageRegistry.tofu `) instead of hard-coding image
strings, making registry or version changes a single-point edit\.

When a job image is resolved through this registry, entries without a
` / ` are treated as relative and prefixed with
` gitlab-ci.images.repository ` / ` github-actions.images.repository `
when set; entries containing a ` / ` are used as-is\. Job image references
that are not registry keys are never prefixed\.



*Type:*
lazy attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  tofu   = "registry.example.com/tofu:1.9";
  python = "registry.example.com/python:3.12";
}

```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs



Declared inputs for this pipeline\. Becomes ` on.workflow_call.inputs `
on GitHub Actions and ` spec.inputs ` on GitLab CI\.

When ` autoEnvInputs = true ` (the default), each input is also
injected as an uppercased environment variable available to all jobs\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  service   = { type = "string"; required = true; description = "Service name to deploy."; };
  dry-run   = { type = "boolean"; default = "false"; description = "Skip destructive steps."; };
  environment = {
    type = "choice";
    options = [ "dev" "stg" "prod" ];
    default = "dev";
  };
}

```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs\.\<name>\.default



Default value\. Must be a string (GitHub Actions requirement)\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs\.\<name>\.description



Human-readable description of this input\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs\.\<name>\.options



Valid choices\. Only meaningful when type = ‘choice’\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs\.\<name>\.required



Whether this input is required\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [interface\.nix](interface.nix)



## inputs\.\<name>\.type



Input type\.



*Type:*
one of “string”, “boolean”, “number”, “environment”, “choice”



*Default:*

```nix
"string"
```

*Declared by:*
 - [interface\.nix](interface.nix)



## jobFactories



Named job factories\. Each factory has a ` fn ` that produces pipeline
config from an argument attrset, and an ` applications ` list of argument
attrsets to apply\.

Factories are referenced by name from ` config.stacks.*.jobFactory ` or
` config.defaultJobFactory `\.



*Type:*
lazy attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  tofu-component.fn = { stack, component, deployment, formatJobName, needs, ... }:
    let jobName = formatJobName [ stack.name component.name deployment ]; in
    {
      jobs.${jobName} = {
        image = "registry.example.com/tofu:1.9";
        script = [ "tofu apply" ];
      };
      jobSets.${jobName}.jobs = [ jobName ];
    };
}

```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.applications



List of argument attrsets to apply to ` fn `\. Each entry calls
` fn <args> ` and merges the result into the pipeline config\.

Typically populated automatically by the stacks engine; set
manually only when using a factory without the stacks module\.



*Type:*
list of (attribute set)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  { stack = "networking"; component = "vpc"; deployment = "prod"; needs = []; }
  { stack = "networking"; component = "dns"; deployment = "prod"; needs = []; }
]

```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.fn



Factory function that receives a context attrset and returns
pipeline-level config (typically ` { jobs = { … }; jobSets = { … }; } `)\.

When used via ` config.stacks `, the context contains:
` { stack, component, deployment, needs, formatJobName, factoryName } `\.
When used via ` applications `, the context is whatever attrset was
passed in that list entry\.



*Type:*
function that evaluates to a(n) (attribute set)



*Example:*

```nix
{ stack, component, deployment, needs, formatJobName, ... }:
let
  jobName = formatJobName [ stack.name component.name deployment ];
in
{
  jobs.${jobName} = {
    image = "registry.example.com/tofu:latest";
    needs = map (n: n.jobSet) needs;
    script = [ "tofu -chdir=stacks/${stack.name}/${component.name} apply" ];
  };
  jobSets.${jobName}.jobs = [ jobName ];
}

```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.matrixJobName



Name of the job rendered in ` matrix ` mode\.



*Type:*
string



*Default:*
the factory name

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.mode



How ` applications ` are rendered\. ` jobs ` calls ` fn ` once per
application\. ` matrix ` renders one job with a variant per
application (see job ` variants `): ` fn ` is called with
references for string arguments that differ between
applications, so it may only use them inside strings\.
Change paths are read per application\. Other differing
arguments must be listed in ` variantArgs `\. ` fn ` must return
exactly one job\.



*Type:*
one of “jobs”, “matrix”



*Default:*

```nix
"jobs"
```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.variantArgs\.name



Name of the ` fn ` argument whose value names each variant in
` matrix ` mode\. ` null ` joins all differing string arguments
with ` - `\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"language"
```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobFactories\.\<name>\.variantArgs\.steps



Name of the ` fn ` argument holding steps specific to one
application\. In ` matrix ` mode ` fn ` gets ` [ ] ` for it and the
steps become that variant’s ` steps `\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"steps"
```

*Declared by:*
 - [job-factories/interface\.nix](job-factories/interface.nix)



## jobSets



Job Sets to group jobs\.



*Type:*
lazy attribute set of (Job Set configuration)



*Default:*

```nix
{ }
```

*Declared by:*
 - [job-sets/interface\.nix](job-sets/interface.nix)



## jobSets\.\<name>\.jobDefaults



Configuration merged into every job listed in ` jobs `\. Use this to
apply shared settings (image, tags, environment variables, etc\.)
without repeating them on each job definition\.



*Type:*
lazy attribute set of raw value



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  image = "registry.example.com/tofu:1.9";
  tags = [ "linux" ];
}

```

*Declared by:*
 - [job-sets/job-set/interface\.nix](job-sets/job-set/interface.nix)



## jobSets\.\<name>\.jobs



Names of jobs that belong to this job set\. Duplicates are removed
automatically\. Jobs listed here receive the ` jobDefaults ` of this
set merged into their config\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "cluster_control-plane_prod" "cluster_node-pools_prod" ]

```

*Declared by:*
 - [job-sets/job-set/interface\.nix](job-sets/job-set/interface.nix)



## jobSets\.\<name>\.needs



Job sets that must complete successfully before any job in this job
set is allowed to run\. Translated to ` needs: ` (GitHub Actions) or
` needs: ` rules (GitLab CI) on each job in the set\.



*Type:*
list of (Job set needs configuration)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  { jobSet = "networking_vpc_prod"; }
  { jobSet = "security_iam_prod"; }
]

```

*Declared by:*
 - [job-sets/job-set/interface\.nix](job-sets/job-set/interface.nix)



## jobSets\.\<name>\.needs\.\*\.jobSet



Name of the job set that must complete before this job set runs\.



*Type:*
string



*Example:*

```nix
"networking_vpc_prod"
```

*Declared by:*
 - [job-sets/job-set/interface\.nix](job-sets/job-set/interface.nix)



## jobSets\.\<name>\.tags



Arbitrary string labels associated with this job set\. Duplicates are
removed automatically\. Tags are used by backends to select or filter
job sets (e\.g\. GitLab runner tag matching)\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "prod" "infra" ]
```

*Declared by:*
 - [job-sets/job-set/interface\.nix](job-sets/job-set/interface.nix)



## jobs



Jobs to run in this pipeline\. Each attribute name becomes the job
identifier used in backend output (` jobs: ` in GitHub Actions,
job keys in GitLab CI)\.



*Type:*
lazy attribute set of (Job configuration)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  build = {
    image = "nixos/nix:latest";
    script = [ "nix build" ];
    tags = [ "linux" ];
  };
  test = {
    image = "nixos/nix:latest";
    needs = [ "build" ];
    script = [ "nix flake check" ];
  };
}

```

*Declared by:*
 - [jobs/interface\.nix](jobs/interface.nix)
 - [job-sets](job-sets)



## jobs\.\<name>\.enable



Whether to enable Job\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts



Artifact configuration for this job\.



*Type:*
submodule



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  upload = { name = "build-output"; paths = [ "dist/" ]; };
  download = { name = "build-output"; };
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.download



Artifact to download before this job runs\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.download\.name



Name of the artifact to download\.



*Type:*
string



*Example:*

```nix
"build-output"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.download\.path



Destination path for the downloaded artifact\. Defaults to the workspace root when null\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
".ci/terraform"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload



Artifact to upload after this job completes\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.gitlab-ci



GitLab CI-specific artifact upload options\.



*Type:*
submodule



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.gitlab-ci\.expire_in



GitLab CI artifact expiry string\. Overrides retentionDays for GitLab CI when set\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"1 week"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.gitlab-ci\.reports



GitLab CI report artifacts\.



*Type:*
null or (attribute set of string)



*Default:*

```nix
null
```



*Example:*

```nix
{ terraform = ".ci/terraform/plan-summary.json"; }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.name



Artifact name\.



*Type:*
string



*Example:*

```nix
"build-output"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.paths



Paths to include in the artifact\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "dist/" "result.log" ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.artifacts\.upload\.retentionDays



Artifact retention in days\. Used by both GitHub Actions and GitLab CI (as expire_in), unless overridden by gitlab-ci\.expire_in\.



*Type:*
null or signed integer



*Default:*

```nix
null
```



*Example:*

```nix
7
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.branches



Branch configuration for job\.



*Type:*
attribute set of (Job branch configuration)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  main.triggers.onPush = true;
  main.changes.paths = [ "src/" ];
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.branches\.\<name>\.changes\.paths



Paths affecting the job\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "src/" "go.sum" ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.branches\.\<name>\.triggers\.onDemand



Whether to enable using this branch as the diff baseline for on-demand pipeline
runs (scheduled or manually triggered), which otherwise have no
natural diff range\. Equivalent to a pull request whose
target/base branch is this one
\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.branches\.\<name>\.triggers\.onMergeRequest



Whether to enable trigger on merge request to branch\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.branches\.\<name>\.triggers\.onPush



Whether to enable trigger on push to branch\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.changesKey



Name of the job whose change-detection key this job uses instead of
its own\. Jobs sharing a key share one ` DIFF_PATHS ` entry (paths are
merged), e\.g\. the plan and deploy jobs of one deployment\.



*Type:*
string



*Default:*
the job name

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.checkout



Git checkout settings\. A bool is accepted as shorthand for
` checkout.enable `\.



*Type:*
(submodule) or boolean convertible to it



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  ref = "production";
  fetchDepth = 0;
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.checkout\.enable



Whether to enable git checkout of the repository\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.checkout\.fetchDepth



Number of commits to fetch during clone/checkout\. ` null ` omits the
setting, relying on the backend default (GitHub Actions: 1,
GitLab CI: project-level Git shallow clone setting, typically 20)\.
Set to ` 0 ` for a full clone with complete history\.



*Type:*
null or signed integer



*Default:*

```nix
null
```



*Example:*

```nix
0
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.checkout\.ref



Git ref (branch, tag, or SHA) to check out for this job, instead of
the ref that triggered the pipeline\.

May reference a variable declared in job ` env ` or workflow env
(e\.g\. a pipeline input exposed via ` autoEnvInputs `) as plain
` $VAR ` or ` ${VAR} `; shell forms like ` ${VAR:-x} ` are not
supported\. An empty value at runtime keeps the default checkout\.

GitHub Actions: passed as ` with.ref ` on the checkout step, with
` $VAR ` translated to ` ${{ env.VAR }} `\.

GitLab CI: the ref is double-quoted in shell, so ` $ ` is expanded\.

GitLab CI: a pipeline is bound to a single ref for every job, so
there is no native per-job override\. This is implemented as
` git fetch origin <ref> && git checkout FETCH_HEAD `, prepended to
the job’s ` before_script ` after the runner’s normal clone\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"production"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.commands



Commands to be executed by the job\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "make build" "make test" ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.env



Environment variables set for all backends\. Merged into GitHub Actions
job-level ` env: ` and GitLab CI ` variables: `\. Backend-specific settings
(` github-actions.env ` and ` gitlab-ci.variables `) take precedence\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  LOG_LEVEL = "debug";
  CONFIG_FILE = "config.json";
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.github-actions



GitHub Actions-specific job configuration\. Accepts any YAML-typed
field supported by GitHub Actions job syntax (e\.g\. ` runs-on `,
` environment `, ` concurrency `)\. Merged with the shared job settings;
backend-specific values take precedence over the shared equivalents\.

Set ` enable = false ` to exclude this job from GitHub Actions output
while keeping it active for other backends\.



*Type:*
open submodule of (YAML value)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  runs-on = "ubuntu-latest";
  environment = "production";
  concurrency = { group = "deploy-prod"; cancel-in-progress = false; };
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.github-actions\.enable



Whether the job is enabled for GitHub Actions\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.github-actions\.conditions



Expressions joined with ` && ` into the job’s ` if `\. Pre-filled
from needs, change detection and triggers; add to it to
extend the condition, or read it to reuse another job’s\.
Each entry must stand alone, so wrap ` || ` in parentheses\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "(github.event_name == 'push' || github.event_name == 'schedule')"
]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.github-actions\."if"



The job’s ` if `\. Set it to replace the generated condition\.



*Type:*
null or string



*Default:*
` conditions ` joined with ` && `, or ` null ` when empty

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.gitlab-ci



GitLab CI-specific job configuration\. Accepts any YAML-typed field
supported by GitLab CI job syntax (e\.g\. ` variables `, ` cache `,
` interruptible `, ` resource_group `)\. Merged with the shared job
settings; backend-specific values take precedence\.

Set ` enable = false ` to exclude this job from GitLab CI output while
keeping it active for other backends\.



*Type:*
open submodule of (YAML value)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  resource_group = "deploy-prod";
  interruptible = false;
  variables.TF_VAR_env = "prod";
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.gitlab-ci\.enable



Whether the job is enabled for GitLab CI\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.image



Image to use for job\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"ubuntu:24.04"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.needs



Jobs needed by the job\.



*Type:*
list of (Needs configuration)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  { job = "build"; }
  { jobSet = "integration"; optional = true; }
]

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.needs\.\*\.artifacts



Whether artifacts from dependency are used\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.needs\.\*\.job



Name of the needed job\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.needs\.\*\.jobSet



Name of the needed job set\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.needs\.\*\.optional



Whether need is optional\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.pipelineCall



Call a child pipeline instead of running commands directly\.
Generates a reusable workflow call (GitHub Actions) or a
` trigger:include: ` job (GitLab CI)\.

When set, ` commands ` and ` script ` on the job are ignored\.
The child pipeline must be declared separately (e\.g\. a pipeline
whose outputs are included via ` gitlab-templates/<name>/template.yml `)\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```



*Example:*

```nix
{
  pipeline = "infra";
  inputs = { service = "api"; environment = "prod"; };
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.pipelineCall\.github-actions\.condition



Extra GitHub Actions expression (without ` ${{ }} `) ANDed into the
calling job’s generated ` if `, e\.g\. to skip the call on pull requests\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"github.event_name != 'pull_request'"
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.github-actions\.extraInputs



Additional GitHub Actions ` with: ` inputs that are NOT forwarded to
the GitLab CI include\. Use this for GHA-only inputs such as
` profile ` (Nix dev-shell selector) or a dynamic ` run_deploy `
expression\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.github-actions\.passSecrets



Whether to pass ` secrets: inherit ` to the called reusable workflow\.
Set to ` false ` to opt out, e\.g\. when calling a public or cross-org
workflow that does not accept inherited secrets\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.allRulesInput



When set to an input name, automatically computes all GitLab CI
rules (MR + push) from the job’s ` branches ` config and passes them
as that input to the child pipeline\. Unlike ` rulesInput `, this can
be set alongside ` rulesInput ` to populate a second input with the
same rule set\. The computed value is merged after ` extraInputs `\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.extraInputs



Additional GitLab CI ` inputs: ` values that are NOT forwarded to
GitHub Actions\. Use this for GitLab CI-only inputs such as
` plan_needs ` (an array of job names or needs-entry objects with
` job `, ` artifacts `, and ` optional ` keys)\.



*Type:*
attribute set of (string or list of (string or (GitLab CI needs entry)))



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.needsInputs

Maps GitLab CI input names to child job name suffixes\. For each
entry, automatically computes the child job names for all dependency
pipelineCall jobs and passes them as needs-entry objects
(` { job, optional = true, artifacts = false } `) as that input to the
child pipeline\. The computed values are merged after ` extraInputs `\.
Example: ` { "plan_needs" = "deploy"; } `



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.pushRulesInput



When set to an input name (e\.g\. ` "deploy_rules" `), automatically
computes push-only GitLab CI rules from the job’s ` branches ` config
and passes them as that input to the child pipeline\. The computed
value is merged after ` extraInputs `\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.rulesInput



When set to an input name (e\.g\. ` "rules" `), automatically computes
all GitLab CI rules (MR + push) from the job’s ` branches ` config and
passes them as that input to the child pipeline\. The computed value
is merged after ` extraInputs `\.

The child pipeline must use the input, for example
` jobs.plan.gitlab-ci.rules = "$[[ inputs.rules ]]" `\. An evaluation
warning is emitted when no job in the child references it, because
its jobs would then run on every pipeline\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.templatePath



Local path to the GitLab CI component template for the called
pipeline (e\.g\. “ci/gitlab-templates/profile-terraform/template\.yml”)\.
When set, takes precedence over looking up the path via
` config.pipelines.<pipeline>.gitlab-ci.templatePath `\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.gitlab-ci\.toChildJobName



Function from a child job name suffix (e\.g\. ` "deploy" `) to the full
child job name as it appears in the parent GitLab CI pipeline (e\.g\.
` "networking_vpc_dev_deploy" `)\. Used by dependent jobs’
` needsInputs ` to compute the actual job names to pass as inputs\.

The default (` lib.id `) is a neutral identity function\. Jobs
override this via ` lib.mkDefault ` to prefix the parent job key with
an underscore separator, e\.g\.
` childJobSuffix: "${name}_${childJobSuffix}" `\. Override
explicitly when a different separator is used, e\.g\.
` childJobSuffix: "${name}:${childJobSuffix}" ` when
` transformJobName ` uses colons\.



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
lib.id
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.inputs



Input values forwarded to the called pipeline on both GitHub Actions
(` with: `) and GitLab CI (` inputs: `)\. Changes-detection inputs
(` changes `, ` changes_key `) are injected automatically on GitHub
Actions when the job has ` branches.default.changes.paths ` configured\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.pipelineCall\.pipeline



Name of a pipeline declared in ` config.pipelines ` to call\. On GitHub
Actions the job is rendered as a ` uses: ` reusable-workflow caller; on
GitLab CI the job is suppressed and an ` include: ` entry pointing to
the pipeline’s ` gitlab-ci.templatePath ` is emitted instead\.



*Type:*
string

*Declared by:*
 - [jobs/job/pipeline-call\.nix](jobs/job/pipeline-call.nix)



## jobs\.\<name>\.process-compose



process-compose-specific job configuration\. Accepts arbitrary
process-compose fields that are merged into the process definition for
this job (e\.g\. ` availability `, ` readiness_probe `)\.

Set ` enable = false ` to exclude this job from process-compose output
while keeping it active for other backends\.



*Type:*
open submodule of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  availability.restart = "on_failure";
  environment = [ "DEBUG=1" ];
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.process-compose\.enable



Whether the job is enabled for process-compose\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.process-compose\.before_script



Commands to run before the main ` commands ` in process-compose\.
Equivalent to ` gitlab-ci.before_script `; use this in
` jobDefaults ` to set up the environment (e\.g\. load a Nix
dev shell) before every job in a job set\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "nix print-dev-env .#profile-tofu > profile-tofu.sh"
  ". ./profile-tofu.sh"
]

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.profile



CI profile (top-level ` profiles `) whose tools are put on ` PATH `
after the job’s own steps and before ` commands `, via the
` profile-enter ` step block\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"renovate"
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.runAlways



Whether the job should run regardless of dependency failure\.
Equivalent to GitLab CI’s ` when: always `\.
On GitHub Actions, adds ` always() ` to the ` if ` condition and guards
required needs with ` (result == 'success' || result == 'failure') ` to
avoid running when dependencies were skipped or canceled (e\.g\. on pull requests)\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps



Backend-neutral steps for this job\. Ordered with ` commands `
(` run ` steps, at default priority, before ` commands ` at ` mkAfter `)\.
A step is a shell ` run ` command, a ` block ` reference into the
pipeline’s ` stepBlocks `, or a raw ` github-actions `/` gitlab-ci ` step\.



*Type:*
list of (submodule)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  { run = "make build"; }
  { block = "nix-cache"; inputs.key = "cargo"; }
]

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.block



Name of a stepBlocks entry to use\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.env



Environment variables for this step\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.github-actions



Raw GitHub Actions step attrs, merged over the rendered step for ` run `/` block ` (native mode); a GitHub-only step on its own\.



*Type:*
null or (attribute set of anything)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.gitlab-ci



GitLab script lines for a GitLab-only step; ignored when ` run ` or ` block ` is set\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.inputs



Inputs passed to the block\. Only valid together with ` block `\.



*Type:*
attribute set of (string or boolean or signed integer)



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.name



Optional display name for the step\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.steps\.\*\.run



Shell command to run\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.tags



Tags associated with the job\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "gke-runner" ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.triggers



Jobs triggering the job\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "deploy" ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants



Render this job as a matrix: one run per variant\. Reference a
variable in any job string with ` ci-lib.variants.ref "<name>" `;
it renders as ` ${{ matrix.<name> }} ` (GitHub Actions) or
` ${<name>} ` (GitLab CI)\. Every variant also gets the variable
` variant `, holding its name\.

Usually set by a job factory with ` mode = "matrix" `\. process-compose
runs one process per variant (` <job>_<variant> `) plus a ` <job> `
process completing after all of them; ` changes ` is ignored there\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  go = {
    vars.language = "go";
    changes = [ "**/*.go" ];
    steps = [ { block = "setup-go"; } ];
  };
  actions.vars.language = "actions";
}

```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.changes



Paths affecting this variant\. When none of them changed, the
variant runs but skips its work\. Empty means always do the work\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps



Steps only this variant runs, before the job’s own steps\.



*Type:*
list of (submodule)



*Default:*

```nix
[ ]
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.block



Name of a stepBlocks entry to use\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.env



Environment variables for this step\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.github-actions



Raw GitHub Actions step attrs, merged over the rendered step for ` run `/` block ` (native mode); a GitHub-only step on its own\.



*Type:*
null or (attribute set of anything)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.gitlab-ci



GitLab script lines for a GitLab-only step; ignored when ` run ` or ` block ` is set\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.inputs



Inputs passed to the block\. Only valid together with ` block `\.



*Type:*
attribute set of (string or boolean or signed integer)



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.name



Optional display name for the step\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.steps\.\*\.run



Shell command to run\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## jobs\.\<name>\.variants\.\<name>\.vars



Matrix variables of this variant\. Names must be valid shell variable names\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [jobs/job/interface\.nix](jobs/job/interface.nix)



## outputs



Declared outputs for this pipeline\. Becomes ` on.workflow_call.outputs `
on GitHub Actions\. GitLab CI does not currently support pipeline-level
outputs\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  plan-summary.value = "${{ jobs.plan.outputs.summary }}";
}

```

*Declared by:*
 - [interface\.nix](interface.nix)



## outputs\.\<name>\.description



Human-readable description of this output\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [interface\.nix](interface.nix)



## outputs\.\<name>\.value



Expression referencing the job output\.
Example: “${{ jobs\.plan\.outputs\.plan }}”



*Type:*
string

*Declared by:*
 - [interface\.nix](interface.nix)



## process-compose\.cli



CLI configuration of process-compose to be passed to process-compose-flake cli\.



*Type:*
raw value



*Default:*

```nix
{ }
```

*Declared by:*
 - [process-compose\.nix](process-compose.nix)



## process-compose\.settings



Configuration of process-compose to be passed to process-compose-flake settings\.



*Type:*
module



*Default:*

```nix
{ }
```

*Declared by:*
 - [process-compose\.nix](process-compose.nix)



## stackDiscovery\.enable



Whether to enable filesystem-based stack discovery\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.component\.configFile



Filename within each component directory imported as a plain Nix
attrset of component options\. May set any component option: ` needs `,
` extraPaths `, ` jobFactory `, ` deployments `, etc\. Values from this file
are applied at normal priority — they win over filesystem-derived
defaults but lose to explicit hand-written config\.

When the file does not exist the component is discovered with
filesystem-derived defaults only\.



*Type:*
string



*Default:*

```nix
"component.nix"
```



*Example:*

```nix
"component.nix"
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.component\.module



A module merged into every component submodule\. Use it to declare
extra options and set filesystem-derived default values\.

The module receives the following read-only options set by the
discovery process (` null ` for hand-written components):

 - ` config.path ` — absolute filesystem path to the component directory
 - ` config.stack ` — name of the containing stack
 - ` _module.args.name ` — name of the component (standard attrset key)

Multiple assignments to ` component.module ` are merged by the NixOS
module system in the usual way\.

Example — auto-detect a buildable package:

```nix
{ config, lib, ... }:
lib.mkIf (config.path != null) {
  options.hasPackage = lib.mkOption { type = lib.types.bool; default = false; };
  config.hasPackage = lib.mkDefault (builtins.pathExists "${config.path}/package/default.nix");
}
```



*Type:*
module



*Default:*

```nix
{ }
```



*Example:*

```nix
{ config, lib, ... }:
lib.mkIf (config.path != null) {
  options.hasPackage = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };
  config.hasPackage = lib.mkDefault (builtins.pathExists "${config.path}/package/default.nix");
}

```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.deployments\.detection



How deployments are identified inside the scanned directory
(` deployments.subdirectory `, or the component directory when
` deployments.subdirectory ` is ` null `)\.

 - ` "directories" `: each subdirectory is a deployment; the directory
   name becomes the key\.
 - ` "files" `: each file whose name ends with ` deployments.extension `
   is a deployment; the extension is stripped to form the key\.



*Type:*
one of “files”, “directories”



*Default:*

```nix
"directories"
```



*Example:*

```nix
"files"
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.deployments\.environmentFromName



Function mapping a discovered deployment directory/file name to the
logical ` environment ` value stored on that deployment\. Applied to
every deployment discovered by the filesystem scan\.

The default is the identity function (deployment key = environment)\.
Override this when your deployment naming convention encodes the
environment as a prefix or substring, e\.g\.:

```nix
environmentFromName = dep: lib.head (lib.splitString "_" dep);
```

This sets ` environment = "dev" ` for a deployment named ` dev_tooling `,
keeping the env-extraction convention in the consuming repository
rather than in the upstream library\.



*Type:*
function that evaluates to a(n) string



*Default:*

```nix
<function>
```



*Example:*

```nix
dep: lib.head (lib.splitString "_" dep)
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.deployments\.extension



File extension used to identify deployment files when
` deployments.detection ` is ` "files" `\. The basename with this
extension stripped becomes the deployment key\.



*Type:*
string



*Default:*

```nix
".tfvars"
```



*Example:*

```nix
".tfvars"
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.deployments\.subdirectory



Subdirectory inside each component that holds deployment entries\.
A component is recognised when this subdirectory exists\.

Set to ` null ` to scan the component directory itself\. In that case
a directory qualifies as a component when it contains at least one
entry matching ` deployments.detection ` (a file with
` deployments.extension `, or a subdirectory)\.



*Type:*
null or string



*Default:*

```nix
"deployments"
```



*Example:*

```nix
null
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.excludeDirs



Subdirectory names to skip during stack-level scanning\. Only applies
when ` stackName ` is null\.



*Type:*
list of string



*Default:*

```nix
[
  "modules"
]
```



*Example:*

```nix
[ "modules" "shared" ]
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.includeComponents



Component names to discover\. ` null ` (the default) discovers every
component\. Useful for a pipeline that only deploys a subset of the
components found under ` path `\.

Needs in ` component.nix ` are filtered to the included components,
since excluded components have no jobs\. Stack-level needs (without
` component `) are kept\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```



*Example:*

```nix
[ "iam" ]
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.path



Root directory to scan\. When ` stackName ` is null (the default),
first-level subdirectories become stack names and second-level
subdirectories that qualify as components become component names\.
When ` stackName ` is set, ` path ` is treated as the stack directory
itself and first-level subdirectories become component names directly\.



*Type:*
absolute path



*Example:*

```nix
./terraform
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stackDiscovery\.stackName



When set, ` path ` is treated as a single stack with this name\.
First-level subdirectories of ` path ` become component names directly,
with no intermediate stack-level directory\.

When null (the default), first-level subdirectories of ` path ` are
treated as stack names\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"infra"
```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)



## stacks



Infrastructure stacks topology\. Each stack declares its deployment
environments and components\. The stack engine generates one factory
application per component × deployment combination and resolves
cross-component ` needs ` within each deployment\.



*Type:*
lazy attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  networking = {
    deployments = { dev = { }; prod = { }; };
    components = {
      vpc = { };
      dns.needs = [ { component = "vpc"; } ];
    };
  };
  cluster = {
    deployments = { dev = { }; prod = { }; };
    components = {
      control-plane.needs = [ { stack = "networking"; } ];
      node-pools.needs    = [ { component = "control-plane"; } ];
    };
  };
}

```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components



Components within this stack\. Each component generates one job per
deployment via the stack’s factory\.



*Type:*
lazy attribute set of (open submodule of (attribute set))



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  vpc = { };
  dns.needs = [ { component = "vpc"; } ];
  cluster.needs = [ { component = "vpc"; } { component = "dns"; } ];
}

```

*Declared by:*
 - [stacks/discover\.nix](stacks/discover.nix)
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.deployments



Deployment environments for this component\. When set, overrides the
stack-level ` deployments ` for this component only\. When null
(the default), the component inherits the stack-level ` deployments `\.



*Type:*
null or (lazy attribute set of (open submodule of (attribute set)))



*Default:*

```nix
null
```



*Example:*

```nix
{
  dev = { };
  stg = { };
  prod = { };
}

```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.deployments\.\<name>\.environment



Logical environment this deployment targets (e\.g\. “dev”, “prod”)\.
Passed to the factory as part of ` settings `\. Defaults to the
deployment name\. Set to null to indicate no environment association\.



*Type:*
null or string



*Default:*

```nix
"‹name›"
```



*Example:*

```nix
"prod"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.extraPaths



Additional glob paths to include in change detection for this
component, beyond what the job factory derives from
stack/component/deployment\. Passed to the factory as ` extraPaths `\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "shared/modules/**" "config/common.yaml" ]
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.jobFactory



Name of a factory in ` config.jobFactories ` used for this component\.
When null, falls back to the stack’s ` jobFactory `, then to
` config.defaultJobFactory `\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"tofu-component"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs



Dependencies on other components or stacks\. By default needs are
resolved within the same deployment as the declaring component\.

Use ` { component = "name"; } ` for a sibling component in the same stack,
` { stack = "name"; } ` for all components of another stack, or
` { stack = "name"; component = "name"; } ` for a specific component in
another stack\. Set ` deployment = "name" ` to pin to a specific deployment,
or ` matchDeployment = { environment = null; } ` to match all deployments
whose ` environment ` value equals the current deployment’s ` environment `\.



*Type:*
list of (submodule)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  { component = "vpc"; }
  { stack = "security"; component = "iam"; }
  { component = "network"; matchDeployment.environment = null; }
]

```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.component



Component name of the dependency\. When null, depends on the
stack-level jobSet (all components of the target stack at
the same deployment)\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"vpc"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.deployment



Explicit deployment name of the dependency\. When null and
` matchDeployment ` is also null, the target deployment is the
same name as the current deployment\. Ignored when
` matchDeployment ` is set\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"dev_tooling"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.matchDeployment



When non-null, resolve to all deployments of the target
stack/component whose deployment settings match every
attribute in this set\. A ` null ` attribute value means
“match targets whose value for that attribute equals the
current deployment’s value”\. Produces zero jobSets when no
deployment matches\. When null (the default), the target
deployment is resolved by the ` deployment ` field (or the
current deployment name when ` deployment ` is also null)\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```



*Example:*

```nix
{ environment = null; }   # same environment as current deployment

```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.matchDeployment\.environment



Match target deployments by ` environment ` value\.

 - ` null ` (default): match targets whose ` environment ` equals the
   current deployment’s ` environment `\.
 - A string: match targets whose ` environment ` equals this value\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"prod"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.optional



When true and ` matchDeployment ` is null, silently skip this
dependency if the resolved target deployment does not exist in
the target component\. Useful when a component has a dep that
only exists for a subset of deployments\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.components\.\<name>\.needs\.\*\.stack



Stack name of the dependency\. When null, uses the current stack\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"networking"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.deployments



Deployment environments\. Attribute names are the deployment keys used
in job naming\. Values may set ` environment ` (logical target environment)
and any additional fields, which are passed to the job factory as
` deploymentConfig ` after module evaluation\.



*Type:*
lazy attribute set of (open submodule of (attribute set))



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  dev = { };
  stg = { };
  prod = { };
}

```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.deployments\.\<name>\.environment



Logical environment this deployment targets (e\.g\. “dev”, “prod”)\.
Passed to the factory as part of ` settings `\. Defaults to the
deployment name\. Set to null to indicate no environment association\.



*Type:*
null or string



*Default:*

```nix
"‹name›"
```



*Example:*

```nix
"prod"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stacks\.\<name>\.jobFactory



Name of a factory in ` config.jobFactories ` used to generate jobs and
jobSets for each component × deployment combination in this stack\.
When null, falls back to ` config.defaultJobFactory `\.

The factory ` fn ` receives
` { stack, component, deployment, settings, needs, formatJobName, factoryName } `
and must return ` { jobs, jobSets } `\. ` settings ` contains all deployment
fields (including ` environment `) plus ` extraPaths ` from the component\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"tofu-component"
```

*Declared by:*
 - [stacks/interface\.nix](stacks/interface.nix)



## stepBlocks



Named, reusable groups of backend-neutral steps with declared inputs\.
Used from job ` steps ` via ` { block = "<name>"; inputs = { ... }; } `\.
Child pipelines inherit the parent’s ` stepBlocks ` (overridable)\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  greet = {
    inputs.who.default = "world";
    steps = { inputs }: [ { run = "echo ${inputs.who}"; } ];
  };
}

```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.description



Used for the composite action description\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.inputs



Declared inputs for this block\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.inputs\.\<name>\.default



Default value\. ` null ` means the input is required\.



*Type:*
null or string or boolean or signed integer



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.inputs\.\<name>\.description



Input description\.



*Type:*
string



*Default:*

```nix
""
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps



Function from ` { inputs } ` to a list of steps\.



*Type:*
function that evaluates to a(n) list of (submodule)

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.block



Name of a stepBlocks entry to use\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.env



Environment variables for this step\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.github-actions



Raw GitHub Actions step attrs, merged over the rendered step for ` run `/` block ` (native mode); a GitHub-only step on its own\.



*Type:*
null or (attribute set of anything)



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.gitlab-ci



GitLab script lines for a GitLab-only step; ignored when ` run ` or ` block ` is set\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.inputs



Inputs passed to the block\. Only valid together with ` block `\.



*Type:*
attribute set of (string or boolean or signed integer)



*Default:*

```nix
{ }
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.name



Optional display name for the step\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## stepBlocks\.\<name>\.steps\.\<function body>\.\*\.run



Shell command to run\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [interface\.nix](interface.nix)



## Child pipelines

Each entry in `<pipeline>.pipelines.<name>` is evaluated as an independent pipeline
instance and accepts the same options as a top-level pipeline (jobs,
jobSets, backend settings, and so on). The options below are specific to
being dispatched as a child of another pipeline.

## \<pipeline>\.pipelines\.\<name>\.github-actions\.dispatch\.callerIf

If condition on the caller job in ci\.yml\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.asComponent



When true, no generate-X/trigger-X dispatch jobs are created in the
parent pipeline for this child\. The component YAML is still rendered
normally via gitlab-ci\.file\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.generateJob\.beforeScript



Extra before_script lines for the generate job\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.generateJob\.extraArtifactPaths



Extra artifact paths included in the generate job, in addition to the generated yml file\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.generateJob\.extraRules



Extra rules prepended to the generate job’s rules list\.



*Type:*
list of attribute set of anything



*Default:*

```nix
[ ]
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.generateJob\.image



Image for the generate job\. Resolved via imageRegistry if a known
key, otherwise used as a literal image reference\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.trigger\.forward



trigger\.forward configuration (e\.g\. { pipeline_variables = true; })\.



*Type:*
null or (attribute set of boolean)



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.trigger\.stage



Stage for the trigger job\.



*Type:*
string



*Default:*

```nix
lib.defaultTo ".post" config.gitlab-ci.defaultStage
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.gitlab-ci\.dispatch\.trigger\.strategy



trigger\.strategy value (e\.g\. ‘depend’)\. Null = fire-and-forget\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.needs



Parent jobs or job-sets that must complete before this pipeline is dispatched\.



*Type:*
list of (Needs configuration)



*Default:*

```nix
[ ]
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.needs\.\*\.artifacts



Whether artifacts from dependency are used\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.needs\.\*\.job



Name of the needed job\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.needs\.\*\.jobSet



Name of the needed job set\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)



## \<pipeline>\.pipelines\.\<name>\.needs\.\*\.optional



Whether need is optional\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [pipelines/pipeline/interface\.nix](pipelines/pipeline/interface.nix)


