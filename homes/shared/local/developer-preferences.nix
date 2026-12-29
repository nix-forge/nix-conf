{
  imports = [ ./codex.nix ];

  # Azure keeps credentials and organization defaults in its own user state.
  home.sessionVariables = {
    AZURE_CORE_COLLECT_TELEMETRY = "no";
    AZURE_CORE_DISABLE_CONFIRM_PROMPT = "no";
    AZURE_CORE_ONLY_SHOW_ERRORS = "no";
    AZURE_CORE_OUTPUT = "jsonc";
    AZURE_CORE_SURVEY_MESSAGE = "no";
  };

  programs.vscode.profiles.default.userSettings."intellij.region" = "americas";
  typography.designLibrary = "full";

  # Both workstations run native Nix packages and services, without a container
  # runtime. Selecting `dev` and `vscode-languages` would otherwise enable the
  # Docker client and its editor integration. Set these per home again if one
  # of them gains a runtime.
  programs.docker-cli.enable = false;
  programs.vscode.docker.enable = false;
}
