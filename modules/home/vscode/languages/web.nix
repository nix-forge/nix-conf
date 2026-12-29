{
  imports = [
    ../default.nix
    ../base/javascript-tools.nix
  ];
  programs.vscode.catalogExtensionIds = [ "bradlc.vscode-tailwindcss" ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[html]"."editor.defaultFormatter" = "vscode.html-language-features";
      "[css]"."editor.defaultFormatter" = "vscode.css-language-features";
      "[scss]"."editor.defaultFormatter" = "vscode.css-language-features";
      "[less]"."editor.defaultFormatter" = "vscode.css-language-features";
    };
  };
}
