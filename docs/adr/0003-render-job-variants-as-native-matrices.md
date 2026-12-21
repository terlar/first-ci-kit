# 3. Render job variants as native matrices

Date: 2026-12-21

## Status

Accepted

## Context

Many jobs run the same work for a set of values: a language, a directory, a
toolchain. Consumers expressed this either as a job factory producing one job
per value, or by writing a matrix in each backend's own syntax. The first
clutters pipelines and wastes runner setup; the second duplicates the
definition per backend and bypasses the single source of truth.

Each backend has its own notion of a matrix, with different limits.
GitHub Actions and GitLab CI expand one job into many runs, but differ in how
values reach the job and in what they show in job names. process-compose has
no matrix at all.

Change detection is configured per job, but the values of a matrix often
care about different paths. Not every backend can decide per run, before the
run starts, whether it is needed.

## Decision

We will let a job declare *variants*: named runs of the same job, each with
its own variables, change paths and extra steps.

- Variants are backend-neutral. Each backend renders them in its native form,
  a matrix where one exists and separate processes otherwise. Job definitions
  refer to variant variables through a neutral reference, never through
  backend syntax.
- Every backend exposes the variant variables, and the variant name, to the
  job in the same way, so a command behaves the same everywhere.
- Job factories may produce one job with variants instead of one job per
  application. This is only allowed when the applications differ in values
  alone, not in structure. The kit checks this and refuses otherwise rather
  than produce a job that differs from what the factory describes.
- A variant whose change paths are untouched still runs, but skips its work
  and succeeds. Dependents see the same set of runs regardless of what
  changed.
- Variant names and variable names are restricted to a safe set, and must not
  collide with each other or with other jobs. They end up in names,
  expressions and scripts across backends, so they are validated once, up
  front.
- Data driving change detection stays inside the job. It is not passed as a
  matrix value, because backends surface matrix values in job names and the
  environment, where it is long, noisy and can be overridden.

## Consequences

- A job varying over values is defined once and rendered natively everywhere,
  with no per-backend matrix definitions to keep in sync.
- Pipelines show one job with several runs instead of many near-identical
  jobs.
- Factories whose applications differ in structure must keep producing
  separate jobs; the kit tells the user so instead of guessing.
- Skipped variants still consume a runner briefly, in exchange for
  predictable dependencies and uniform behaviour across backends.
- Change detection for variants is implemented separately per backend, so
  each needs its own tests.
- Names that were previously free-form, such as paths, must be mapped to the
  allowed set before they can name a variant.
