final: _: {
  workstation-runtime = (import ../../flake/rust-workspace.nix { pkgs = final; }).packages;
}
