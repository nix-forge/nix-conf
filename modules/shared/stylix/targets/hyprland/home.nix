{
  homeManager =
    { config, lib, ... }:
    let
      cfg = config.stylix.targets.hyprland;
      colors = config.lib.stylix.colors;
    in
    {
      key = "nix-conf/stylix/hyprland/homeManager";
      imports = [ (import ../../profile.nix).homeManager ];
      _file = __curPos.file;
      options.stylix.targets.hyprland.custom.enable =
        lib.mkEnableOption "the desktop Hyprland styling"
        // {
          default = true;
        };
      config =
        lib.mkIf
          (
            config.stylix.enable
            && cfg.enable
            && cfg.custom.enable
            && config.wayland.windowManager.hyprland.enable
          )
          {
            wayland.windowManager.hyprland.settings.config = {
              general = {
                border_size = lib.mkDefault 1;
                gaps_in = lib.mkDefault 5;
                gaps_out = lib.mkDefault 10;
                "col.active_border" = lib.mkIf cfg.colors.enable (lib.mkForce "rgb(${colors.base04})");
                "col.inactive_border" = lib.mkIf cfg.colors.enable (lib.mkForce "rgb(${colors.base02})");
              };
              decoration = {
                # Match the standard floating-window corner at 1x. GTK client
                # decorations on the desktop read this same logical radius.
                rounding = 20;
                rounding_power = 2;
                active_opacity = 1.0;
                inactive_opacity = 1.0;
                shadow = {
                  enabled = lib.mkDefault true;
                  range = 12;
                  render_power = 3;
                };
                blur = {
                  enabled = lib.mkDefault false;
                };
              };
              animations.enabled = true;
            };
          };
    };
}
