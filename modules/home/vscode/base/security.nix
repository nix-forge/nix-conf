{ lib, ... }:
let
  mkDefaults = import ../../.mk-defaults.nix lib;
in
{
  programs.vscode.profiles.default.userSettings = mkDefaults {
    # Workspace Trust restricts code execution from unfamiliar projects.
    "security.workspace.trust.enabled" = true;
    "security.workspace.trust.startupPrompt" = "always";
    "security.workspace.trust.untrustedFiles" = "newWindow";
    "task.allowAutomaticTasks" = "off";
    "http.proxyStrictSSL" = true;
    "extensions.verifySignature" = true;

    # Forward only explicitly chosen ports, to loopback on the client.
    "remote.autoForwardPorts" = false;
    "remote.localPortHost" = "localhost";

    "telemetry.telemetryLevel" = "off";
    "workbench.enableExperiments" = false;
    "workbench.settings.enableNaturalLanguageSearch" = false;
    "redhat.telemetry.enabled" = false;
  };
}
