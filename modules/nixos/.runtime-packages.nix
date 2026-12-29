# Feature helper binaries. Prefer the runtime overlay's package set, and build
# from the same sources for hosts that import a module without that overlay.
pkgs: pkgs.workstation-runtime or (import ../../flake/rust-workspace.nix { inherit pkgs; }).packages
