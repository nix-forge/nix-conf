{ lib, pkgs, ... }: {
  imports = [ ../default.nix ];

  programs.vscode.catalogExtensionIds = [ "golang.go" ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[go]"."editor.defaultFormatter" = "golang.go";
      "go.alternateTools" = {
        gopls = lib.getExe pkgs.gopls;
        dlv = lib.getExe pkgs.delve;
      };
      "go.toolsManagement.autoUpdate" = false;
      "go.toolsManagement.checkForUpdates" = "off";
      "go.survey.prompt" = false;
      "go.formatTool" = "default";
    };
  };
}
