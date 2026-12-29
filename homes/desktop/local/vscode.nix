{ config, ... }:
let
  foreground = config.lib.stylix.colors.base05;
in
{
  programs.vscode.profiles.default.userSettings = {
    # Keep remote indexing and on-save compiler work responsive alongside the
    # desktop and its other builds.
    "rust-analyzer.cachePriming.numThreads" = 2;
    "rust-analyzer.check.extraEnv".CARGO_BUILD_JOBS = "2";
  };
  programs.vscode.remote.clientSettings = {
    "editor.scrollbar.verticalScrollbarSize" = 8;
    "editor.scrollbar.horizontalScrollbarSize" = 8;
    "workbench.colorCustomizations" = {
      "scrollbar.shadow" = "#00000000";
      "scrollbarSlider.background" = "#${foreground}5C";
      "scrollbarSlider.hoverBackground" = "#${foreground}85";
      "scrollbarSlider.activeBackground" = "#${foreground}85";
    };

    "remote.SSH.remotePlatform" = {
      # Both aliases target the same machine.
      macbook = "macOS";
      macbook-pro-m4 = "macOS";
    };
  };
}
