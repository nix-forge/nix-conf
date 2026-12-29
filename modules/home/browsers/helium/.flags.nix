{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
in
{
  programs.helium.flags = [
    "--no-first-run"
    "--no-default-browser-check"
    "--disable-features=ChromeWhatsNewUI,OptimizationGuideModelDownloading,OptimizationHintsFetching,OptimizationTargetPrediction"
  ]
  ++ lib.optionals isLinux [
    # Chromium selects Wayland automatically and applies driver-specific GPU workarounds.
    "--enable-features=TouchpadOverscrollHistoryNavigation,OverlayScrollbar:mode/overlay"
  ];
}
