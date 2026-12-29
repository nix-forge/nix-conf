{
  config,
  inputs,
  lib,
  ...
}:
let
  suite = config.programs.browserSuite;
  inherit (suite) scrolling;
  inherit (suite.shared) profile search;
  mkDefaults = import ../../.mk-defaults.nix lib;
  gecko = (import ../shared/.gecko.nix { inherit lib; }) {
    inherit suite;
    browser = "zen";
    inherit (config.programs.zen-browser) profiles;
    configDirectory = "${config.home.homeDirectory}/Library/Application Support/Zen";
  };
in
{
  imports = [
    inputs.zen-browser.homeModules.beta
    ../shared
    ./.shopping.nix
  ];

  programs.zen-browser = {
    enable = lib.mkDefault true;
    enablePrivateDesktopEntry = lib.mkDefault true;
    inherit (gecko) policies;

    profiles.default = {
      id = lib.mkDefault 0;
      isDefault = lib.mkDefault true;
      name = lib.mkDefault "default";
      userContent = lib.mkAfter (builtins.readFile ../shared/emoji-presentation.css);
      settings = mkDefaults (
        profile.commonSettings
        // profile.scrolling.${scrolling}
        // {
          "zen.theme.hide-unified-extensions-button" = false;
          "zen.window-sync.enabled" = true;
          "zen.window-sync.sync-only-pinned-tabs" = true;
          "zen.workspaces.continue-where-left-off" = true;
        }
      );
      search = {
        force = lib.mkDefault true;
        engines = search.commonEngines;
      };
    };
  };
}
