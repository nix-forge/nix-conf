{ lib, ... }: {
  imports = [
    ../default.nix
    ../../dev/agentic-tui/agent-skills.nix
  ];
  programs.agent-skills.clients.copilot.enable = lib.mkDefault true;
  programs.vscode.profiles.default = {
    # Microsoft VS Code bundles a matching Copilot Chat extension.
    userSettings = {
      ## Copilot
      # Base
      "chat.agent.maxRequests" = 50;
      "chat.agent.enabled" = true;
      "github.copilot.nextEditSuggestions.enabled" = false; # this is annoying
      "chat.viewSessions.orientation" = "stacked";

      # Use the normal approval flow and disable terminal rule-based approvals.
      "chat.permissions.default" = "default";
      "chat.tools.global.autoApprove" = false;
      "chat.tools.terminal.enableAutoApprove" = false;

      # Keep lifecycle hooks and automatic startup of editor-managed MCP
      # servers off. Configured MCP servers can still be started on demand.
      "chat.useHooks" = false;
      "chat.mcp.autostart" = "never";

      # Opt out of trace export and optional code indexing and web queries.
      "github.copilot.chat.otel.enabled" = false;
      "github.copilot.chat.otel.captureContent" = false;
      "github.copilot.chat.workspace.enableCodeSearch" = false;
      "github.copilot.chat.workspace.codeSearchExternalIngest.enabled" = false;
      "github.copilot.chat.codesearch.enabled" = false;
      "github.copilot.chat.anthropic.tools.websearch.enabled" = false;
      "github.copilot.chat.anthropic.tools.websearch.maxUses" = 5;

      "inlineChat.notebookAgent" = false;
      "github.copilot.chat.notebook.enhancedNextEditSuggestions.enabled" = false;
      "github.copilot.chat.notebook.followCellExecution.enabled" = false;
    };
  };
}
