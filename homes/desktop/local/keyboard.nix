{
  config,
  lib,
  myLib,
  osConfig,
  pkgs,
  ...
}:
let
  workspaces = builtins.fromJSON (builtins.readFile ../../shared/local/keyboard/workspaces.json);
  namedWorkspaces = builtins.listToAttrs (
    lib.imap1 (
      offset: key: lib.nameValuePair key (toString (workspaces.numberedCount + offset))
    ) workspaces.named
  );
  input = osConfig.site.host.workKeyboard;
  terminalBrowserId = "web-terminal-browser";
  terminalBrowser = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = terminalBrowserId;
    text = ''
      # A separate data directory keeps Chrome from forwarding to the regular browser.
      exec ${lib.getExe config.programs.chrome.package} \
        --ozone-platform=wayland \
        --class=${terminalBrowserId} \
        --user-data-dir=${lib.escapeShellArg "${config.xdg.configHome}/${terminalBrowserId}"} \
        --no-first-run --no-default-browser-check --new-window "$@"
    '';
  };
in
{
  imports = [ ../../shared/local/keyboard/ghostty.nix ];

  keyboard.macosShortcuts = {
    enable = true;
    deviceNames = [ input.name ];
    ignoredDeviceNames = input.excludedNames;
    applications.terminals = [ terminalBrowserId ];
  };

  xdg.desktopEntries.${terminalBrowserId} = lib.mkIf config.keyboard.macosShortcuts.enable {
    name = "Web Terminal Browser";
    comment = "Open web consoles with native terminal shortcuts";
    exec = lib.getExe terminalBrowser;
    icon = "utilities-terminal";
    categories = [
      "Network"
      "WebBrowser"
    ];
    terminal = false;
    settings.StartupWMClass = terminalBrowserId;
  };

  # Shifted and unshifted chords target the same workspace on both systems.
  # Hyprland counts from one and Rift commands count from zero.
  desktop.workflow = lib.mkIf config.keyboard.macosShortcuts.enable {
    workspaceCount = workspaces.numberedCount;
    inherit namedWorkspaces;
  };

  wayland.windowManager.hyprland.settings = lib.mkIf config.keyboard.macosShortcuts.enable {
    workspace_rule = lib.mapAttrsToList (name: layout: {
      workspace = namedWorkspaces.${name};
      inherit layout;
    }) workspaces.layouts;

    window_rule =
      lib.mapAttrsToList (name: apps: {
        match = {
          class = "(?i)^(${lib.concatMapStringsSep "|" lib.escapeRegex apps.linux})$";
          float = false;
          modal = false;
        };
        workspace = namedWorkspaces.${name};
      }) workspaces.appRoutes
      ++ [
        {
          # Zoom's meeting and sharing surfaces have their own placement.
          match = {
            class = "^zoom$";
            initial_title = "^Zoom Workplace$";
          };
          workspace = namedWorkspaces.Z;
          float = true;
        }
      ];

    # Keep Zen's Ctrl+Alt+number shortcuts available inside the browser.
    bind =
      lib.imap1
        (index: layout: {
          _args = [
            "CTRL + ALT + SHIFT + ${toString index}"
            (lib.generators.mkLuaInline ''
              function()
                local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
                if workspace then
                  local selector = workspace.addressable_name
                  if workspace.id then
                    selector = tostring(workspace.id)
                  elseif not workspace.special then
                    selector = "name:" .. selector
                  end
                  hl.workspace_rule({ workspace = selector, layout = ${builtins.toJSON layout} })
                end
              end
            '')
          ];
        })
        [
          "dwindle"
          "master"
          "scrolling"
        ];
  };
}
