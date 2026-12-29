{ lib, pkgs, ... }: {
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [ "mads-hartmann.bash-ide-vscode" ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[shellscript]" = {
        "editor.tabSize" = 2;
        "editor.insertSpaces" = true;
        "editor.defaultFormatter" = "mads-hartmann.bash-ide-vscode";
      };

      "bashIde.shellcheckPath" = lib.getExe pkgs.shellcheck;
      # Analyze open and sourced files without crawling unopened templates and build outputs.
      "bashIde.backgroundAnalysisMaxFiles" = 0;
      "bashIde.shfmt.path" = lib.getExe pkgs.shfmt;
      # Respect project .editorconfig; these options match the existing shell style.
      "bashIde.shfmt.binaryNextLine" = true;
      "bashIde.shfmt.caseIndent" = true;
      "bashIde.shfmt.spaceRedirects" = true;
      "bashIde.shfmt.simplifyCode" = true;
    };
  };
}
