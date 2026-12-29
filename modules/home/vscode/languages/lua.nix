{ lib, pkgs, ... }: {
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [ "sumneko.lua" ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[lua]"."editor.defaultFormatter" = "sumneko.lua";
      "Lua.misc.executablePath" = lib.getExe pkgs.lua-language-server;
    };
  };
}
