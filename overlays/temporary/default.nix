# The registry of every deviation from upstream; `just overrides` lists it.
# See ../README.md for the record format and how to add or retire one.
{
  inputs,
  pkgs ? null,
  lib ? pkgs.lib,
}:
let
  myLib = import ../../lib { inherit lib; };

  # Explicit registration keeps helper files from becoming active records.
  files = {
    azure-cli-darwin-dependency-tests = ./azure-cli-darwin-dependency-tests.nix;
    bitwarden-system-theme = ./bitwarden-system-theme.nix;
    cargo-llvm-cov-build-target = ./cargo-llvm-cov-build-target.nix;
    ccache-darwin-sdk-settings-tests = ./ccache-darwin-sdk-settings-tests.nix;
    television-man-page = ./television-man-page.nix;
    lldb-darwin-codesign = ./lldb-darwin-codesign.nix;
    pdfplumber-type-stubs = ./pdfplumber-type-stubs.nix;
    home-manager-protected-apps = ./home-manager-protected-apps.nix;
    home-manager-named-boot-launchers = ./home-manager-named-boot-launchers.nix;
    home-manager-profile-font-cache = ./home-manager-profile-font-cache.nix;
    darwin-app-management-consent = ./darwin-app-management-consent.nix;
    darwin-application-signatures = ./darwin-application-signatures.nix;
    nixd-navigation-errors = ./nixd-navigation-errors.nix;
    nixd-release = ./nixd-release.nix;
    rift-wm-update = ./rift-wm-update.nix;
    jellyfin-caption-defaults = ./jellyfin-caption-defaults.nix;
    prowlarr-torrentdownload = ./prowlarr-torrentdownload.nix;
    microsocks-credential-files = ./microsocks-credential-files.nix;
    determinate-darwin-tests = ./determinate-darwin-tests.nix;
    determinate-libgit2-trailing-slash = ./determinate-libgit2-trailing-slash.nix;
    gnome-calendar-toolbar = ./gnome-calendar-toolbar.nix;
    gtksourceview-xvfb = ./gtksourceview-xvfb.nix;
    hypridle-condition-inhibitors = ./hypridle-condition-inhibitors.nix;
    nixos-anywhere-ssh-host-check = ./nixos-anywhere-ssh-host-check.nix;
    hyprlock-graphics-cleanup = ./hyprlock-graphics-cleanup.nix;
    hyprglass = ./hyprglass.nix;
    hyprland-subsurface = ./hyprland-subsurface.nix;
    nautilus-compact-sidebar = ./nautilus-compact-sidebar.nix;
    noctalia-compact-controls = ./noctalia-compact-controls.nix;
    raspberry-pi-cached-kernel = ./raspberry-pi-cached-kernel.nix;
    raspberry-pi-initrd-terminfo = ./raspberry-pi-initrd-terminfo.nix;
    prismlauncher-darwin-tests = ./prismlauncher-darwin-tests.nix;
    prismlauncher-darwin-jar-layout = ./prismlauncher-darwin-jar-layout.nix;
    mpv-darwin-signing-layout = ./mpv-darwin-signing-layout.nix;
    rea-node-24 = ./rea-node-24.nix;
    resources-compact-sidebar = ./resources-compact-sidebar.nix;
    semgrep-tomli = ./semgrep-tomli.nix;
    swift-clang-hardening = ./swift-clang-hardening.nix;
    taplo-schemastore-catalog = ./taplo-schemastore-catalog.nix;
    t3code-darwin-vendor-gui = ./t3code-darwin-vendor-gui.nix;
    t3code-linux-command-editing = ./t3code-linux-command-editing.nix;
    vscode-debugpy-endpoint-storage = ./vscode-debugpy-endpoint-storage.nix;
    vscode-java-shared-telemetry-setting = ./vscode-java-shared-telemetry-setting.nix;
    vscode-jupyter-extension-size = ./vscode-jupyter-extension-size.nix;
    vscode-kotlin-activation = ./vscode-kotlin-activation.nix;
  };
in
myLib.overrides.mkRegistry {
  inherit inputs;
  packages = pkgs;
  location = name: "overlays/temporary/${name}.nix";
  records = lib.mapAttrs (
    _: file:
    import file {
      inherit
        inputs
        pkgs
        lib
        myLib
        ;
    }
  ) files;
}
