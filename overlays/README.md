# Overrides and overlays

An override is a place where this configuration deviates from upstream because
something is broken, missing or tied to one version. Each should end one day, so
each has a record in one registry, whatever file it takes effect in.

```console
just overrides                       # every override, those needing attention first
just overrides hyprland-subsurface   # one record in full
```

The list is generated from the registry and from the calls that use it, so it
cannot fall behind the code. `nix flake check` fails if a record is unused or its
upstream changed since the last review.

An ordinary preference is not an override, even when it needs `lib.mkForce`. It
belongs in the module that owns the setting and needs no record.

## Where things live

| Change | Location |
| --- | --- |
| Record of an override | `temporary/<name>.nix`, registered in [`temporary/default.nix`](temporary/default.nix) |
| Patch data for a record | `temporary/patches/` |
| Where package repairs apply, on which platforms and in what order | [`packages.nix`](packages.nix) |
| Lasting package selection shared by the whole configuration | [`permanent/`](permanent/) |
| Independently useful package recipe or named variant | `pkgs/`, the separate nixpkgs-personal repository |
| Module settings, wrapper flags derived from options, feature selection | The owning module |

Classify a change by what it repairs, not by its syntax. Rewriting upstream Nix
source, replacing an upstream module with `disabledModules` or patching a package
is an override. An `overrideAttrs` that defines a reusable variant is a recipe and
belongs in nixpkgs-personal, which must not depend on this repository.

[`default.nix`](default.nix) composes the overlay. Each target installs it through
`nixpkgsArgs.overlays`, and attached homes share their host's package set, so
modules use plain attributes such as `pkgs.prismlauncher`. Keep a repair as narrow
as its problem: the GtkSourceView repair reaches only Virt Manager, and
`pkgs.gtksourceview4` stays as upstream defines it.

## Records

| Kind | Record has | Use it with | When upstream changes |
| --- | --- | --- | --- |
| Repair | `apply`, a function from the upstream value to the repaired one | `fixes.apply "name" value` | Evaluation fails until reviewed |
| Setting | Neither `apply` nor `supportedVersion` | `fixes.apply "name" setting`, in the module that needs it | Evaluation fails until reviewed |
| Port | `supportedVersion`, for a patch or plugin written for one release | `fixes.supports "name" package` | The caller chooses the fallback |

Every record has:

- `reason`: what goes wrong without it.
- `upstream`: the issue, pull request or source to look at.
- `removal`: a concrete condition that someone else could check.
- `inputPath`: the flake input that owns the upstream source.

A repair or a setting also says what it was last checked against, in one of two
ways:

- `reviewedSources = { "<path in the input>" = "<fingerprint>"; }`: the upstream
  files and directories the override rewrites or depends on, with the fingerprint
  each had at the last review. Evaluation fails when one of them differs or is
  gone. An update of the input that leaves them alone asks for nothing.
- `reviewedRevision`: the revision of the input. Evaluation fails after every
  update of the input. Use it when the upstream cannot be narrowed to paths, or
  when the input is pinned to one revision by hand.

Never derive either from the lock file or from the current source, which would
accept every update without a review.

Name every path whose change could make the override wrong or unnecessary: the
recipe directory of a repaired package, each further recipe the repair reaches
into, the module file a rewrite reads. A change elsewhere in the input, such as in
a dependency or a shared builder, does not ask for a review, so name that path too
when the override relies on it.

The fingerprint of a file is its SHA-256. The fingerprint of a directory is the
SHA-256 of one line per file below it, `<SHA-256>  ./<path>`, in byte order of the
paths. `just overrides <name>` prints the current value of each changed path.

Optional fields:

- `affectedVersions = { from = "1.2.0"; until = "1.4.0"; }`: evaluation fails for a
  package outside this interval. The upper bound is exclusive.
- `appliesTo` with `packageName`: a predicate on the incoming package. The override
  stops applying by itself once it is false, and the list reports it as no longer
  needed. `packageName` may be a dotted path below `pkgs`.
- `evidence`: links to runs that showed the problem and the repair.

Put further constraints in comments in the record. The logic is
[`lib.overrides`](../lib/overrides/default.nix), which is tested with the other
library functions.

Import the registry where it is used:

```nix
fixes = import ../../overlays/temporary { inherit inputs pkgs; };
```

A repair to an upstream module returns a module for `imports`. Construct that
registry with `{ inherit inputs lib; }`, because resolving imports must not depend
on `pkgs`.

## Add an override

1. Check that upstream has no fix that an input update would bring.
2. Add and register the record.
3. Use it: package repairs in `packages.nix`; everything else in the owning module.
   Prefer an existing package option over replacing an upstream module.
4. Keep upstream's own tests enabled. Automated tests here cover `lib/` only; see
   [validation](../CONTRIBUTING.md#validation).
5. Build the changed package on its platform. Report evaluation, build and runtime
   evidence separately.

## Review or retire one

When an input update reports that an override needs review:

1. Test the unmodified upstream on the affected platform. A merged pull request or
   closed issue is a reason to look, not proof that the pinned source works.
2. If it works, remove the record, its registration, its patch and every use that
   `just overrides <name>` lists.
3. If it is still broken, confirm that the override applies and works, then record
   the review: copy the current fingerprints from `just overrides <name>` into
   `reviewedSources`, or advance `reviewedRevision` or the version range.

For a port, update the patch or plugin in nixpkgs-personal first, then
`supportedVersion`.

The guard only detects that the input, or a path the record names, changed. It does
not notice changes outside those paths, contact upstream, build packages or show
that anything works at runtime. Reviews of past updates are in this file's Git
history.
