{ inputs, pkgs, ... }:
let
  fixes = import ../../../../overlays/temporary { inherit inputs pkgs; };
in
{
  imports = [ ../default.nix ];

  programs.vscode = {
    catalogExtensionIds = [ "jetbrains.kotlin-server" ];
    catalogExtensionOverrides."jetbrains.kotlin-server" = fixes.apply "vscode-kotlin-activation";
    profiles.default.userSettings = {
      "files.associations"."*.kts" = "kotlin";
      "[kotlin]" = {
        "editor.defaultFormatter" = "JetBrains.kotlin-server";
        "editor.tabSize" = 4;
      };
      "intellij.dataSharing" = "none";
      "intellij.workspace.reloadOnBuildFileSave" = "prompt";
    };
  };
}
