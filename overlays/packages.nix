{ inputs, pkgs }:
let
  fixes = import ./temporary { inherit inputs pkgs; };
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux system;
  swift = fixes.apply "swift-clang-hardening" pkgs.swift;
in
{
  cargo-llvm-cov = fixes.apply "cargo-llvm-cov-build-target" pkgs.cargo-llvm-cov;
  television = fixes.apply "television-man-page" pkgs.television;
  nixf = fixes.apply "nixd-release" pkgs.nixf;
  nixt = fixes.apply "nixd-release" pkgs.nixt;
  nixd = fixes.apply "nixd-navigation-errors" (fixes.apply "nixd-release" pkgs.nixd);
  taplo = fixes.apply "taplo-schemastore-catalog" pkgs.taplo;
  rea = fixes.apply "rea-node-24" pkgs.rea;
  vscode-extensions = pkgs.vscode-extensions // {
    ms-python = pkgs.vscode-extensions.ms-python // {
      debugpy = fixes.apply "vscode-debugpy-endpoint-storage" pkgs.vscode-extensions.ms-python.debugpy;
    };
    ms-toolsai = pkgs.vscode-extensions.ms-toolsai // {
      jupyter = fixes.apply "vscode-jupyter-extension-size" pkgs.vscode-extensions.ms-toolsai.jupyter;
    };
  };
}
// pkgs.lib.optionalAttrs (system == "aarch64-darwin") {
  t3code = fixes.apply "t3code-darwin-vendor-gui" pkgs.t3code;
}
// pkgs.lib.optionalAttrs isDarwin {
  ccache = fixes.apply "ccache-darwin-sdk-settings-tests" pkgs.ccache;
  lldb = fixes.apply "lldb-darwin-codesign" pkgs.lldb;
  rift-wm = fixes.apply "rift-wm-update" pkgs.rift-wm;
  azure-cli = fixes.apply "azure-cli-darwin-dependency-tests" pkgs.azure-cli;
  signal-desktop = fixes.apply "darwin-application-signatures" pkgs.signal-desktop;
  mpv = fixes.apply "mpv-darwin-signing-layout" pkgs.mpv;
  zoom-us = fixes.apply "darwin-application-signatures" pkgs.zoom-us;
  prismlauncher = fixes.apply "prismlauncher-darwin-jar-layout" (
    pkgs.prismlauncher.override {
      prismlauncher-unwrapped = fixes.apply "prismlauncher-darwin-tests" pkgs.prismlauncher-unwrapped;
    }
  );
  inherit swift;
  classic-mouse-scroll = pkgs.classic-mouse-scroll.override { inherit swift; };
  ocr-capture = pkgs.ocr-capture.override { inherit swift; };
  quiet-indicator = pkgs.quiet-indicator.override { inherit swift; };
  vorssaint = pkgs.vorssaint.override { inherit swift; };
}
// pkgs.lib.optionalAttrs isLinux {
  bitwarden-desktop = fixes.apply "bitwarden-system-theme" pkgs.bitwarden-desktop;
  t3code-command-editing = fixes.apply "t3code-linux-command-editing" pkgs.t3code;
  jellyfin-web = fixes.apply "jellyfin-caption-defaults" pkgs.jellyfin-web-personal;
  microsocks = fixes.apply "microsocks-credential-files" pkgs.microsocks;
  # Keep the dependency repair local to the selected Virt Manager package.
  virt-manager = pkgs.virt-manager.override {
    gtksourceview4 = fixes.apply "gtksourceview-xvfb" pkgs.gtksourceview4;
  };
  hypridle = fixes.apply "hypridle-condition-inhibitors" pkgs.hypridle;
  hyprlock = fixes.apply "hyprlock-graphics-cleanup" pkgs.hyprlock;
  hyprland = fixes.apply "hyprland-subsurface" pkgs.hyprland;
}
