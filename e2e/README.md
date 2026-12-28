# End-to-end tests

Unit tests (`nix eval .#tests.first-ci-kit`) check the generated YAML. These
tests check the **behaviour** of the generated CI on real GitHub Actions and
GitLab CI: a change is pushed to a sandbox repo and the jobs that actually ran
are compared with what should have run.

They run on every PR that touches the module, packages or `e2e/`
(`.github/workflows/e2e.yml`).

## Layout

```
e2e/
  run.sh          driver: list | prepare | sync | run <scenario> <platform> | all [platform]
  lib.sh          job-name normalisation and expectation checking
  selftest.sh     offline test of lib.sh (no CI access needed)
  scenarios/*.sh  one scenario per file
  fixture/        a small project using first-ci-kit (flake-parts, 3 components x 2 deployments, matrix checks)
```

## How a run works

1. `prepare` copies `fixture/` into a work repo (`~/.cache/first-ci-kit-e2e/repo`)
   and generates its CI files with **this checkout** of first-ci-kit
   (`--override-input first-ci-kit path:<repo>`, no lock file committed). The
   code under test is what gets tested.
2. A scenario applies a change in a git worktree of that repo and pushes it to
   the **sandbox** repos (`terlar/first-ci-kit-e2e` on GitHub and GitLab):
   - `event=pr`: a throwaway branch plus a PR/MR targeting `main`.
   - `event=push`: the default branch (after resetting it to the fixture).
   - `event=branch-push`: only a throwaway branch (expects no pipeline).
3. It waits for the pipeline of that commit, normalises job names so both
   platforms compare equal, and checks the scenario's `expect`.

### Job names

| Platform | Raw | Normalised |
|---|---|---|
| GitHub reusable workflow | `base_net_dev / plan` | `base_net_dev_plan` |
| GitHub matrix | `checks (tf)` | `checks_tf` |
| GitLab component | `base_net_dev_plan` | unchanged |
| GitLab matrix | `checks: [tf, tf]` | `checks_tf` |

### Expectations

Each `expect` entry is `<kind> <regex>` against normalised names:

| Kind | Passes when |
|---|---|
| `ran` | at least one job matches and all matches succeeded |
| `idle` | no matching job succeeded or failed (absent or skipped) |
| `variant-skipped` | a matrix job ran but its guard skipped the work |

An empty `expect=()` means "no pipeline should appear".

### Reading a failure

The job summary opens with a results table, failures first. Each failed scenario has a
callout with the reason, the failed expectations and the job graph; a failure also
raises an annotation on the run. Problems that are the environment's fault (GitLab CI
quota exceeded, no runner, runner failure) are labelled "ENVIRONMENT PROBLEM, not a
code failure". Rate limiting while looking for a pipeline fails the scenario instead of
counting as "no pipeline".

### Job graph

In CI each scenario (GitHub and GitLab) appends a Mermaid graph of the pipeline (jobs and `needs`,
colored by outcome) to the run's job summary. It comes from `pipeline-graph`, which
also works standalone on any generated workflow or GitLab file, without results:
`nix run .#pipeline-graph -- .github/workflows/ci.yml`.

## Running locally

Needs `gh`, `glab`, `jaq` or `jq`, `git`, `nix`, logged in to github.com and gitlab.com
(the driver pins `GH_HOST`/`GITLAB_HOST`, and pushes over https with those
logins). The `gh` token needs the `workflow` scope.

```bash
export SANDBOX_GITHUB=terlar/first-ci-kit-e2e SANDBOX_GITLAB=terlar/first-ci-kit-e2e
e2e/run.sh sync                          # prepare and reset sandbox main to the fixture
e2e/run.sh run 01-single-component-pr github
e2e/run.sh all                           # every scenario, both platforms
E2E_SKIP_PREPARE=1 e2e/run.sh all gitlab # reuse the prepared repo
e2e/selftest.sh                          # offline
```

## CI and secrets

The workflow uses the `e2e` GitHub Environment of this repo with two secrets,
each scoped to the sandbox repos only:

- `E2E_GITHUB_TOKEN`: fine-grained PAT for `terlar/first-ci-kit-e2e` with
  Contents, Pull requests, Actions (read) and Workflows (write).
- `E2E_GITLAB_TOKEN`: access token for the GitLab sandbox project with
  `api` and `write_repository`, role Maintainer.

Only same-repo PRs run it (fork PRs have no secrets). Runs are serialised
(`concurrency: e2e`) because the sandbox `main` is shared, and platforms run
as separate jobs against separate sandbox repos.

GitLab has a CI minutes quota, so on PRs only the GitHub platform runs by default.
Add the `e2e-gitlab` label to a PR to run both (it stays in effect for later pushes).
To run on demand, use workflow_dispatch with the `platform` input:
`gh workflow run e2e -f platform=gitlab --ref <branch>`.

The GitLab sandbox `main` must allow force-push, because `sync` and push
scenarios reset it.

## Adding a scenario

Copy a file in `scenarios/`. Define `desc`, `event`, `change()` (use
`bump <path>` to append a harmless unique line, or create files) and `expect`.
`e2e/run.sh list` shows what is registered.

## Backlog

- Push with several commits (diff covers `before..after`); first push of a new
  branch (`before` is all zeros).
- Delete-only change: GitHub filters deletes, GitLab `rules:changes` does not.
- Cross-stack `needs` ordering on push, optional needs on PRs, `stg` waiting on `dev`.
- Failure propagation: a failing component, summary job red, unrelated jobs run.
- Artifact round trip: the plan from `plan` is what `deploy` reads (partially covered by scenario 08).
- Features the fixture does not use yet: `runAlways`, `forceRunAll` /
  `workflow_dispatch`, `triggers.onDemand`/schedule, `extraPaths`, `changesKey`,
  per-backend `enable = false`, step blocks.

## Known behaviours the suite encodes

- GitLab `rules:changes:paths` treats a trailing `**` like `*` (one level), so
  the kit emits `dir/**/*` for GitLab. Scenario 06 guards this.
- The GitLab variant guard needs `git` in the job image (`alpine/git` with its
  entrypoint cleared in the fixture). Without git it fails safe and runs every
  variant.
