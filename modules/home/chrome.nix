{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  bitwarden = config.programs.browserSuite.chromium.heliumExtensions.bitwarden or null;
  shortcuts = import ./browsers/shared/.bitwarden-shortcuts.nix { inherit lib pkgs; };
  autofill = shortcuts.chromiumProfile {
    profileDirectory =
      if isDarwin then
        "${config.home.homeDirectory}/Library/Application Support/Google/Chrome/Default"
      else
        "${config.xdg.configHome}/google-chrome/Default";
    processName = if isDarwin then "Google Chrome" else "chrome";
    platform = if isDarwin then "mac" else "linux";
    chord = if isDarwin then shortcuts.mac else shortcuts.chromeLinux;
    extension = bitwarden;
  };
in
{
  options.programs.chrome.package = lib.mkPackageOption pkgs "google-chrome" { };

  config = {
    home.packages = lib.optional isLinux config.programs.chrome.package;
    home.activation.configureChromeBitwardenShortcut = lib.mkIf (bitwarden != null) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${lib.getExe autofill} || printf '%s\n' 'Could not set the Chrome Bitwarden shortcut.' >&2
      ''
    );
  };
}
