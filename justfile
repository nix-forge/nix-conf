set shell := ["bash", "-euo", "pipefail", "-c"]
set positional-arguments

# Absolute Git checkout reference for helpers that need an explicit source.
flake := justfile_directory()

import "hosts/shared/local/justfile"

[private]
default:
    @{{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} --list --unsorted

# Build a NixOS host without activating it.
[group('NixOS')]
os-build hostname *args:
    @{{ quote(just_executable()) }} os build "$@"

# Build a NixOS host and preview its activation without applying changes.
[group('NixOS')]
os-preview hostname *args:
    @{{ quote(just_executable()) }} os dry-activate "$@"

# Build and activate a NixOS host and make it the boot default.
[group('NixOS')]
os-switch hostname *args:
    @{{ quote(just_executable()) }} os switch "$@"

# Build a NixOS host and make it the boot default without activating it.
[group('NixOS')]
os-boot hostname *args:
    @{{ quote(just_executable()) }} os boot "$@"

# Build and activate a NixOS host without changing the boot default.
[group('NixOS')]
os-test hostname *args:
    @{{ quote(just_executable()) }} os test "$@"

# Build a Darwin host without activating it.
[group('Darwin')]
darwin-build hostname *args:
    @{{ quote(just_executable()) }} darwin build "$@"

# Build and activate a Darwin host.
[group('Darwin')]
darwin-switch hostname *args:
    @{{ quote(just_executable()) }} darwin switch "$@"

# Evaluate the flake and build its checks on this platform.
[group('Checks')]
check *args:
    nix flake check --no-write-lock-file "$@"

# Evaluate the host closures and flake checks without building or using IFD.
[group('Checks')]
check-eval:
    nix store add-path ./flake/dev
    # Prepare guarded module replacement sources before read-only flake evaluation.
    nix eval --no-update-lock-file --no-allow-import-from-derivation --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: host: host.config.system.build.toplevel.drvPath)' >/dev/null
    nix eval --no-update-lock-file --no-allow-import-from-derivation --json .#darwinConfigurations --apply 'builtins.mapAttrs (_: host: host.system.drvPath)' >/dev/null
    nix eval --no-update-lock-file --no-allow-import-from-derivation --raw .#packages.aarch64-linux.raspberry-pi-installer.drvPath >/dev/null
    nix flake check --no-build --no-update-lock-file --no-allow-import-from-derivation

# Run library function tests with the pinned Nix runner.
[group('Checks')]
test *args:
    nix develop --no-write-lock-file --command nix-unit --flake '.#libTests' "$@"

# Count tracked source and configuration by language.
[group('Checks')]
cloc *args:
    @cloc --config .config/cloc.options "$@" .

# Run Noctalia's unit tests, which its package skips in system builds.
[group('Checks')]
noctalia-test *args:
    nix build --no-link --no-write-lock-file .#noctalia-compact-controls.tests.unit "$@"

# List every override of upstream: why it exists, where it is used, when to remove it.
[group('Checks')]
overrides name='':
    nix eval --no-write-lock-file --json .#overrides | jq -r --arg name "$1" -f overlays/report.jq

# Record validation or performance measurements in private storage.
[group('Checks')]
evidence *args:
    nix run .#workstation-evidence -- "$@"

# Print the required validation inventory as JSON.
[group('Checks')]
validation-manifest:
    nix eval --json .#validationManifest

# Run Rust formatting, Clippy, docs and static policy checks.
[group('Rust')]
rust-check:
    nix develop .#ciRust --command rust-workspaces check

# Refresh and check RustSec advisories separately from reproducible checks.
[group('Rust')]
rust-audit:
    nix develop .#ciRust --command rust-workspaces audit

# Run rust-analyzer statistics or diagnostics (--verbose or --diagnostics).
[group('Rust')]
rust-analyze flag="":
    nix develop .#ciRust --command rust-workspaces analyzer ${1:+"$1"}

# Run native Rust suites and doctests across Cargo workspaces.
[group('Rust')]
rust-test:
    nix develop .#ciRust --command rust-workspaces test

# Collect LCOV from nix-seal's regular Rust tests.
[group('Rust')]
rust-coverage:
    nix develop .#rustAnalysis --command bash -ec 'cd nix-seal; mkdir -p target; exec env RUSTC_WRAPPER= RUSTC_WORKSPACE_WRAPPER= cargo llvm-cov nextest --locked --workspace --all-features --lib --bins --tests --lcov --output-path target/coverage.lcov'

# Mutate a nix-seal crate and run its tests on a copy of the checkout.
[group('Rust')]
rust-mutate output package="seal-core":
    nix develop .#rustAnalysis --command bash -ec 'output=$(realpath -m -- "$1"); cd nix-seal; exec env RUSTC_WRAPPER= RUSTC_WORKSPACE_WRAPPER= cargo mutants --package "$2" --gitignore=true --cargo-arg=--locked --timeout 120 --build-timeout 600 --output "$output"' bash "$1" "$2"

# Run a stable Cargo command with the compiler cache enabled for that invocation.
[group('Rust')]
rust-cached +args:
    nix develop .#rustAnalysis --command env CARGO_INCREMENTAL=0 RUSTC_WRAPPER=sccache RUSTC_WORKSPACE_WRAPPER= cargo "$@"

# Build a package natively when architectures match, otherwise cross-compile.
[group('Packages')]
[script("bash", "-euo", "pipefail")]
linux-build target package repository='.':
    build_system="$(nix eval --impure --raw --expr builtins.currentSystem)"
    case "$build_system" in
        x86_64-linux|aarch64-linux) ;;
        *) echo 'error: Linux builds require a Linux builder; run this command on a Linux host' >&2; exit 1 ;;
    esac
    case "$1" in
        x86_64-linux|aarch64-linux) ;;
        *) echo 'error: unsupported Linux target' >&2; exit 1 ;;
    esac

    umask 077
    state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nix-conf/builds"
    mkdir -p "$state_dir"
    job_dir="$(mktemp -d "$state_dir/job.XXXXXXXX")"
    launcher="$(nix build --out-link "$job_dir/launcher" --print-out-paths .#build-linux-package)"
    expression="$(nix store add-path ./scripts/build-package.nix)"
    nix-store --add-root "$job_dir/expression" --indirect -r "$expression" >/dev/null
    echo "Build record: $job_dir" >&2
    exec "$launcher/bin/build-linux-package" {{ quote(flake + "/" + repository) }} "$build_system" "$1" "$2" "$job_dir" "$expression"

# Build an aarch64-linux package with the same native or cross-compile policy.
[group('Packages')]
arm-build package repository='.': (linux-build "aarch64-linux" package repository)

# Update all root flake inputs, or only the named inputs.
[group('Maintenance')]
update *inputs:
    nix flake update "$@"

# Build the website and serve it on this machine.
[group('Maintenance')]
docs:
    nix run --no-write-lock-file .#documentation-preview

# Format the checkout with the flake's configured formatter.
[group('Maintenance')]
fmt:
    nix fmt

# Install this clone's pre-commit and pre-push hooks.
[group('Maintenance')]
hooks:
    nix develop --command true

# Clean old generations with nh (use --dry to preview and --keep to retain generations).
[group('Maintenance')]
clean *args:
    nh clean all "$@"

# Run the repository-pinned nix-seal CLI.
[group('Secrets')]
secret *args:
    nix run .#nix-seal -- "$@"
