{
  config,
  lib,
  pkgs,
  ...
}:
let
  suite = config.programs.browserSuite;
  inherit (suite) scrolling;
  inherit (suite.shared) profile search;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  mkDefaults = import ../../.mk-defaults.nix lib;
  gecko = (import ../shared/.gecko.nix { inherit lib; }) {
    inherit suite;
    browser = "firefox";
    inherit (config.programs.firefox) profiles;
    configDirectory = "${config.home.homeDirectory}/Library/Application Support/Firefox";
  };
in
{
  imports = [ ../shared ];

  programs.firefox = {
    enable = lib.mkDefault true;
    # Preserve existing Linux profiles when Home Manager changes its default.
    configPath = lib.mkIf (!isDarwin) (lib.mkDefault ".mozilla/firefox");
    # Policies live in the macOS defaults domain, so Darwin does not need a
    # wrapFirefox rebuild that strips Mozilla's application signature.
    package = lib.mkIf isDarwin (lib.mkDefault pkgs.firefox-bin-unwrapped);
    inherit (gecko) policies;

    profiles.default = {
      id = lib.mkDefault 0;
      isDefault = lib.mkDefault true;
      userContent = builtins.readFile ../shared/emoji-presentation.css;
      settings = mkDefaults (profile.commonSettings // profile.scrolling.${scrolling});
      search = {
        force = lib.mkDefault true;
        engines = search.commonEngines;
      };
    };
  };

  home.activation.reconcileFirefoxInstallRegistry = lib.mkIf isDarwin (
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${gecko.reconcileInstallRegistry}
    ''
  );
}
