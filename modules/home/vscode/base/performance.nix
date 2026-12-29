{ lib, ... }:
let
  mkDefaults = import ../../.mk-defaults.nix lib;
in
{
  programs.vscode.profiles.default.userSettings = mkDefaults {
    # Let VS Code fall back to the DOM renderer when WebGL is unsuitable.
    "terminal.integrated.gpuAcceleration" = "auto";
    # Keep terminal reconnection on window reload. Avoid relaunching old
    # shells and their startup hooks after quitting VS Code.
    "terminal.integrated.persistentSessionReviveProcess" = "never";

    # Bound open editor models per window. VS Code closes the least recently
    # used eligible tabs and protects sticky tabs and unsaved edits.
    "workbench.editor.limit.enabled" = true;
    "workbench.editor.limit.value" = 32;
    "workbench.editor.limit.excludeDirty" = true;

    # Generated trees are still visible and searchable with explicit overrides.
    # Avoid excluding build/dist globally: some projects keep source there.
    "files.watcherExclude" = {
      "**/.git/objects/**" = true;
      "**/.git/subtree-cache/**" = true;
      "**/node_modules/**" = true;
      "**/.venv/**" = true;
      "**/__pycache__/**" = true;
      "**/.mypy_cache/**" = true;
      "**/.pytest_cache/**" = true;
      "**/.ruff_cache/**" = true;
      "**/.cache/clangd/index/**" = true;
      "**/target/**" = true;
    };

    "cSpell.ignorePaths" = [
      "**/.git/**"
      "**/.venv/**"
      "**/__pycache__/**"
      "**/node_modules/**"
      "**/target/**"
      "**/package-lock.json"
      "**/*.dll"
    ];
  };
}
