# Binding vocabulary shared by the desktop modules. The bindings use Hyprland's
# Lua API, so callers emit them only when `lua` holds.
{ config, lib }:
let
  macShortcuts = config.keyboard.macosShortcuts.enable or false;
  inherit (config.wayland.windowManager.hyprland) enable configType;
  bind = key: dispatcher: {
    _args = [
      key
      (lib.generators.mkLuaInline dispatcher)
    ];
  };
in
{
  inherit macShortcuts bind;
  lua = enable && configType == "lua";
  # A hyprlang session keeps the rest of the feature, so only say what it lacks.
  luaWarnings =
    feature:
    lib.optional (enable && configType != "lua")
      "${feature} skips its Hyprland key bindings and hooks, which need wayland.windowManager.hyprland.configType = \"lua\".";
  exec = key: command: bind key "hl.dsp.exec_cmd(${builtins.toJSON command})";

  # Application tools and window management use different chords under macOS
  # style shortcuts, where Control+Alt alone belongs to the window manager.
  appMod = if macShortcuts then "CTRL + ALT + SUPER" else "SUPER";
  windowMod = if macShortcuts then "CTRL + ALT" else "SUPER";
}
