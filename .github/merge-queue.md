# Merge queue operations

Passing Dependabot PRs enter the protected main merge queue after workflow
completion. The package updater is also eligible in nixpkgs-personal.
The reconciler reads API metadata and executes its pinned shared action.
It owns automatic admission; no separate auto-merge workflow is needed.
Changes under `.github/`, `actions/`, `scripts/` and `workflow-templates/`
require maintainer admission, including files renamed out of those paths.
Forks, drafts, failing checks, missing checks, changed heads and GitHub review
requirements cannot be bypassed by queue admission.

GitHub suppresses merge_group workflow events after GITHUB_TOKEN mutations.
The reconciler explicitly dispatches missing required workflows against the
queue ref, and dependency review compares main with the queue commit. Existing
runs are reused, including failed runs. An hourly schedule recovers missed
events and queue refs that were not yet available during the original run.

The Merge queue admission commit status records one automatic admission per PR
head. If a group fails, fix the PR and push a new commit. For a confirmed transient
failure, rerun failed jobs or deliberately requeue the unchanged PR. Automation
never repeatedly rebuilds the same rejected head. A maintainer may run Reconcile
merge queue manually after enqueueing to start any missing queue workflows.

Required checks and merge queue rules remain enforced. CI runs on PRs and merge
groups; it does not repeat the same full build after a successful queued merge.
CodeQL retains its main-branch scan.

Shared queue regression tests live in [nix-forge/ci](https://github.com/nix-forge/ci).
Repository-owned automated tests cover Nix library functions; nix-seal retains Rust tests.

macOS jobs use the supported macos-26 image. nix-seal retains its legacy
macos-14 matrix labels only as required-check identifiers; runs-on selects
macos-26. This avoids leaving existing branch protections waiting for renamed
checks during the runner migration. GitHub retires macos-14 on November 2, 2026.

Dispatched checks can be absent from GitHub's merge-queue status summary even
when their check suites succeeded. The trusted reconciler reports completed,
successful dispatch jobs as same-name commit statuses, linked to the actual job.
It waits for the full workflow set, verifies the latest attempt and live queue
SHA, and never reports skipped or missing jobs as successful. A newer incomplete
attempt invalidates earlier adapter statuses. Required contexts and the expected
GitHub Actions app remain unchanged.

## Discovered lockfile checks

The lockfile matrix discovers tracked nested flakes. Require the stable
`Flake lock health` aggregate, which waits for the entire matrix and fails when
any matrix result is failed, cancelled or skipped. New lockfiles therefore become
required automatically, and removing a partition does not leave a required check
named after a deleted file. Existing per-lockfile requirements migrate to this
aggregate only after it passes PR and native merge-group validation. Other
required checks and their GitHub Actions app binding remain unchanged.

## Retiring check names

Publish and validate replacement workflows before changing required contexts on
`main`. Live branch protection is administered separately from these source
changes: removing a workflow file or renaming a job does not retire its
requirement, and a required context that no workflow reports blocks the queue.
Keep the other required checks and their GitHub Actions app bindings.

This repository still publishes `Reject removed secret-manager runtime
references` from `ci.yml` and `Fuzz CRX extraction` from `fuzz.yml`, and the
reconciler waits for both workflows. Retire the first by removing its job, its
`queue-completion` `needs` entry and its required context together. Retire the
second by removing `fuzz.yml`, both of its entries in
`reconcile-merge-queue.yml` and its required context together. A submodule's
check names are retired in the repository that publishes them; homelab still has
to replace its four `Flake Check (x86_64-linux N/4)` contexts with
`Flake Check (x86_64-linux)`.
