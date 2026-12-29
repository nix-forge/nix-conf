# Repository instructions

## Before you start

Before changing configuration or code, read `CONTRIBUTING.md` for repository
boundaries, module conventions, and validation. For domain exploration or
terminology changes, read the relevant `GLOSSARY.md` terms.

For work spanning sessions or parallel writers, maintain the task brief yourself
and pass it to workers and reviewers.

## Desktop build placement

Run the full `nixosConfigurations.desktop` build on the host named `desktop`.
`just os-build desktop` builds it and `just os-switch desktop` also activates
it. Both work from any host and build on `desktop`.

Evaluation-only commands may run anywhere. The native Linux builder remains
available for isolated Linux packages and checks, not the desktop system
closure. Use the host's configured compiler parallelism.

On `desktop`, run one Nix evaluation or build at a time, counting your
subagents' too. Each evaluation holds several GiB in the calling process,
outside the Nix daemon's memory limits.

## Public documentation

In docs, glossaries, issues, screenshots, and captured output, publish portable
technical explanations and reviewed evidence; keep personal context and raw
captures in private local storage.
