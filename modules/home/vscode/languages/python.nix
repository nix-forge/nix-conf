{
  lib,
  config,
  pkgs,
  ...
}:
{
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [
    "ms-python.python"
    "charliermarsh.ruff"
    "astral-sh.ty"
  ];
  programs.vscode.profiles.default = {
    # Retain the newer Python client. Interpreters stay project-owned and
    # ty/Ruff use explicit Nix executables below; no implicit Pylance pack.
    extensions = [ pkgs.vscode-extensions.ms-python.debugpy ];

    userSettings = {
      "[python]" = {
        "editor.tabSize" = 4;
        "editor.defaultFormatter" = "charliermarsh.ruff";
        "editor.formatOnSaveMode" = "file";
        "editor.codeActionsOnSave" = {
          "source.fixAll.ruff" = "explicit";
          "source.organizeImports.ruff" = "explicit";
        };
      };

      "notebook.formatOnSave.enabled" = false;
      "notebook.codeActionsOnSave" = {
        "notebook.source.fixAll.ruff" = "explicit";
        "notebook.source.organizeImports.ruff" = "explicit";
      };

      "ruff.path" = [ (lib.getExe pkgs.ruff) ];
      "ty.path" = [ (lib.getExe pkgs.ty) ];
      "ty.diagnosticMode" = "openFilesOnly";
      # Project Ruff configuration owns lint rules; do not hide diagnostics globally.
      "ruff.configurationPreference" = "filesystemFirst";
      "python.languageServer" = "None"; # using ty instead
      "python.experiments.enabled" = false;
      "python.testing.autoTestDiscoverOnSaveEnabled" = false;

      "python.terminal.activateEnvironment" = !config.programs.direnv.enable;
    };
  };
}
