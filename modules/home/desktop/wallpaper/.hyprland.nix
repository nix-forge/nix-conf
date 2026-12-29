# Rotate mode's Hyprland key bindings, and reapplying the wallpaper to a
# reconnected display.
{
  lib,
  pkgs,
  hypr,
  wallpaperPicker,
}:
{
  wayland.windowManager.hyprland.settings.bind = lib.mkIf hypr.lua (
    lib.mkAfter [
      (hypr.exec "${hypr.windowMod} + SHIFT + W" "${lib.getExe' pkgs.systemd "systemctl"} --user start desktop-wallpaper-rotate.service")
      (hypr.exec "${hypr.windowMod} + SHIFT + B" (lib.getExe wallpaperPicker))
    ]
  );
  wayland.windowManager.hyprland.extraConfig = lib.mkIf hypr.lua ''
    hl.on("monitor.added", function(monitor)
      local name = monitor.name
      if name:match("^[%w_.:-]+$") then
        local unit = "$(${lib.getExe' pkgs.systemd "systemd-escape"} --template=desktop-wallpaper-reapply@.service -- " .. name .. ")"
        hl.dispatch(hl.dsp.exec_cmd("${lib.getExe' pkgs.systemd "systemctl"} --user --no-block start " .. unit))
      end
    end)
  '';
}
