{ lib, pkgs, ... }:
let
  mkDefaults = import ../../.mk-defaults.nix lib;
in
{
  imports = [ ../catalog.nix ];
  programs.vscode.catalogExtensionIds = [
    "dbaeumer.vscode-eslint"
    "esbenp.prettier-vscode"
    "oxc.oxc-vscode"
  ];
  programs.vscode.profiles.default = {
    userSettings = mkDefaults {
      "prettier.requireConfig" = true;
      "prettier.resolveGlobalModules" = false;
      # Config discovery is recursive, so an embedded project can start the
      # linter for the entire editor workspace. Make editor linting opt-in.
      "oxc.enable.oxlint" = false;
      "oxc.requireConfig" = true;
      # Oxfmt has its own client and is not gated by requireConfig.
      "oxc.enable.oxfmt" = false;
      "oxc.path.oxfmt" = lib.getExe pkgs.oxfmt;
      "oxc.path.oxlint" = lib.getExe pkgs.oxlint;
      "eslint.run" = "onSave";
      "oxc.lint.run" = "onSave";
    };
  };
}
