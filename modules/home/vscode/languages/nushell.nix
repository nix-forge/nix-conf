{ lib, pkgs, ... }: {
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [ "thenuprojectcontributors.vscode-nushell-lang" ];
  programs.vscode.profiles.default = {
    userSettings."nushellLanguageServer.nushellExecutablePath" = lib.getExe pkgs.nushell;
  };
}
