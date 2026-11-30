# 2. Provide CI tooling through prebuilt profiles

Date: 2026-11-30

## Status

Proposed

## Context

CI jobs that run tools from a flake have to evaluate it first. Evaluation
fetches nixpkgs and the other flake inputs on every job, which often costs
more than the work the job does. Jobs that only need a handful of binaries
pay this price repeatedly, and the price grows with every new job.

The tools themselves are usually already in a binary cache. What a job lacks
is their store path, and a store path can only be known by evaluating.

Consumers have solved this locally with the same pattern: declare the tools
per job type, record their store paths in a file committed to the repository,
fetch those paths in CI, and fall back to evaluating the flake when they are
not cached. A cache warmup job, an upload of flake inputs and lazily fetched
pre-commit hooks grew around it. Each copy has its own scripts, naming and
conventions.

first-ci-kit already owns pipeline generation and git hook integration, and
keeps its root flake free of nixpkgs so that consumers pay nothing for it.
Pipeline rendering must remain independent of nixpkgs.

## Decision

We will offer *profiles*: named sets of tools that CI jobs put on `PATH`
from a prebuilt store path instead of evaluating the flake.

- A profile declares its tools as a function of a package set, in the style
  of `withPackages`. Profiles are system-agnostic; one configured system is
  recorded for CI.
- Each profile's store path is recorded in a backend-neutral *registry* file
  in the repository. A git hook keeps it current, so a stale registry fails
  CI. Its location is configurable.
- Jobs name the profile they use. The pipeline gains a step that fetches the
  recorded path from the cache, falling back to evaluating the flake.
- The scripts doing this are rendered into the generated pipelines, not
  fetched at job time. Repository-specific behaviour, such as how to verify
  that a path is cached, is injected through options.
- first-ci-kit provides an optional cache warmup job, triggered when the
  registry changes, and an optional upload of flake inputs to the cache.
- Pre-commit hooks may be fetched lazily, so a profile running pre-commit
  carries only the hooks that run.
- Rendering pipelines never applies a profile's package function or reads
  the registry. Only profile names and plain options are used, so rendering
  stays free of nixpkgs.
- Whether a job may write to the cache is a property of the job, not of the
  profile.

## Consequences

- Jobs using a profile skip flake evaluation whenever the recorded path is
  cached, and still work when it is not.
- Consumers replace their local copies of the pattern with configuration,
  and get one tested implementation across backends.
- Every change affecting a profile now also changes the committed registry.
  Contributors need the git hook, and automated updates must run it.
- Registry paths are only useful once the cache holds them; until the warmup
  job has run, jobs use the slower fallback.
- Only one system is recorded. Runners on other systems always fall back to
  evaluation.
- Generated pipelines grow by the rendered scripts, mitigated by rendering
  them as reusable actions where the backend supports it.
- Backends differ in how `PATH` changes carry to later steps, so each
  backend needs its own way of entering a profile.
