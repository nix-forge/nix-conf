{
  render =
    {
      lib,
      font,
      fontSizes,
      paletteName,
    }:
    let
      desktopTextSize = fontSizes.desktop * 4.0 / 3.0;
      noctaliaBodyTextSize = 14.0;
      desktopScale = desktopTextSize / noctaliaBodyTextSize;
      popupScale = fontSizes.popups * 1.0 / fontSizes.desktop;

      # AppKit on macOS 27 uses a 30 pt bar with 13 pt text on a display without a
      # notch. Keep those proportions as desktop text changes. Wayland scales the output.
      referenceMenuTextSize = 13.0;
      referenceMenuHeight = 30.0;
      menuScale = desktopTextSize / referenceMenuTextSize;
    in
    {
      accessibility.ui_scale = desktopScale;
      theme = {
        mode = "dark";
        source = "custom";
        custom_palette = paletteName;
        pure_black_dark = false;
      };

      shell = {
        font_family = font;
        button_borders = false;
        input_borders = true;
        popup_borders = true;
        card_borders = false;
        popup_shadows = false;
        # Use each surface's own logical radius at the default scale.
        corner_radius_scale = 1.0;
        panel = {
          transparency_mode = "glass";
          borders = lib.mkDefault true;
          border_color = "#ffffff30";
          border_width = 1.0;
          shadow = false;
          list_item_background = false;
        };
      };
      bar.default = {
        scale = menuScale;
        font_scale = referenceMenuTextSize / noctaliaBodyTextSize;
        font_family = font;
        thickness = builtins.floor (referenceMenuHeight * menuScale + 0.5);
        background_opacity = lib.mkDefault 0.76;
        border_width = 0.0;
        shadow = false;
        radius = 0;
        margin_ends = 0;
        margin_edge = 0;
        padding = 20;
        widget_spacing = 18;
        # macOS highlights the open menu's item, not the hovered one.
        hover_highlight = false;
        font_weight = 500;
        capsule = false;
        capsule_padding = 10;
        capsule_thickness = 0.8;
      };
      notification = {
        scale = popupScale;
        background_opacity = lib.mkDefault 0.94;
        border = true;
      };
      osd = {
        scale = popupScale;
        background_opacity = lib.mkDefault 0.94;
        border = true;
      };
      widget = {
        tray = {
          icon_color = "on_surface";
          match_adjacent_spacing = true;
        };
      };
    };
}
