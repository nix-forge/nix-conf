{ config, lib, ... }:
let
  hypr = import ./.hypr.nix { inherit config lib; };
  inherit (hypr) bind macShortcuts;
  desktopMod = hypr.windowMod;
  windowMod = if macShortcuts then "ALT" else desktopMod;
  cfg = config.desktop.workflow;
  directionalBindings =
    lib.concatMap
      (
        direction:
        let
          focus = "hl.dsp.focus({ direction = ${builtins.toJSON direction.hyprland} })";
          move = "hl.dsp.window.move({ direction = ${builtins.toJSON direction.hyprland} })";
        in
        [
          (bind "${windowMod} + ${direction.key}" focus)
          (bind "${windowMod} + SHIFT + ${direction.arrow}" move)
        ]
        ++ lib.optionals (!macShortcuts) [
          (bind "${desktopMod} + ${direction.arrow}" focus)
          (bind "${windowMod} + SHIFT + ${direction.key}" move)
        ]
      )
      [
        {
          key = "H";
          arrow = "LEFT";
          hyprland = "l";
        }
        {
          key = "J";
          arrow = "DOWN";
          hyprland = "d";
        }
        {
          key = "K";
          arrow = "UP";
          hyprland = "u";
        }
        {
          key = "L";
          arrow = "RIGHT";
          hyprland = "r";
        }
      ];
  bindWorkspace = key: workspaceId: [
    (bind "${windowMod} + ${key}" "hl.dsp.focus({ workspace = ${builtins.toJSON workspaceId} })")
    (bind "${windowMod} + SHIFT + ${key}" "hl.dsp.window.move({ workspace = ${builtins.toJSON workspaceId}, follow = false })")
  ];
  workspaceBindings =
    lib.concatMap (
      workspace: bindWorkspace (if workspace == 10 then "0" else toString workspace) (toString workspace)
    ) (lib.range 1 cfg.workspaceCount)
    ++ lib.concatLists (lib.mapAttrsToList bindWorkspace cfg.namedWorkspaces);
in
{
  options.desktop.workflow = {
    enable = lib.mkEnableOption "a predictable Hyprland keyboard and pointer workflow";

    workspaceCount = lib.mkOption {
      type = lib.types.ints.between 1 10;
      default = 10;
      description = "Numbered workspace keys are 1–9, with 0 for the tenth workspace.";
    };

    namedWorkspaces = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        B = "10";
      };
      description = "Additional workspace key-to-ID mappings. The key is also the workspace's display name.";
    };

    terminalCommand = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "uwsm app -- ghostty";
      description = "Optional long-lived terminal command for the configured terminal shortcut.";
    };
  };

  config = lib.mkIf cfg.enable {
    warnings = hypr.luaWarnings "desktop.workflow";
    assertions = [
      {
        assertion =
          lib.intersectLists (map lib.toUpper (builtins.attrNames cfg.namedWorkspaces)) (
            [
              "Q"
              "F"
              "SPACE"
              "RETURN"
              "TAB"
              "LEFT"
              "RIGHT"
              "UP"
              "DOWN"
              "H"
              "J"
              "K"
              "L"
            ]
            ++ map toString (lib.range 1 cfg.workspaceCount)
            ++ lib.optional (cfg.workspaceCount == 10) "0"
          ) == [ ];
        message = "desktop.workflow.namedWorkspaces must not reuse numbered workspace keys or window-management shortcuts.";
      }
    ];
    wayland.windowManager.hyprland.settings.workspace_rule = lib.mkIf hypr.lua (
      lib.mapAttrsToList (name: workspace: {
        inherit workspace;
        default_name = name;
      }) cfg.namedWorkspaces
    );
    wayland.windowManager.hyprland.settings.bind = lib.mkIf hypr.lua (
      lib.mkAfter (
        [
          (bind (if macShortcuts then "SUPER + SHIFT + W" else "${desktopMod} + Q") "hl.dsp.window.close()")
          (bind (
            if macShortcuts then "${desktopMod} + SHIFT + F" else "SUPER + F"
          ) "hl.dsp.window.fullscreen({ action = \"toggle\" })")
          (bind "${desktopMod} + SHIFT + SPACE" "hl.dsp.window.float({ action = \"toggle\" })")
          (bind "${desktopMod} + mouse:272" "hl.dsp.window.drag()")
          (bind "${desktopMod} + mouse:273" "hl.dsp.window.resize()")
        ]
        ++ lib.optional (cfg.terminalCommand != null) (
          bind (
            if macShortcuts then "${desktopMod} + RETURN" else "SUPER + SHIFT + RETURN"
          ) "hl.dsp.exec_cmd(${builtins.toJSON cfg.terminalCommand})"
        )
        ++ lib.optionals macShortcuts [
          # keyboard.macosShortcuts sends this for Command+Q. macOS quits every
          # window of an application, so ask each one to close.
          (bind "${hypr.appMod} + Q" ''
            function()
              local active = hl.get_active_window()
              if not active then return end
              for _, window in ipairs(hl.get_windows()) do
                if window.class == active.class then
                  hl.dispatch(hl.dsp.window.close({ window = window }))
                end
              end
            end'')
          (bind "ALT + TAB" "hl.dsp.window.cycle_next()")
          (bind "ALT + SHIFT + TAB" "hl.dsp.window.cycle_next({ next = false })")
          (bind "${desktopMod} + TAB" "hl.dsp.focus({ workspace = \"previous\" })")
        ]
        ++ directionalBindings
        ++ workspaceBindings
      )
    );
  };
}
