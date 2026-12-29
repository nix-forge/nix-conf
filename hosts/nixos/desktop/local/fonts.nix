{
  config,
  lib,
  self,
  pkgs,
  ...
}:
{
  # The RGB-stripe OLED can use LCD antialiasing in individual renderers.
  # Grayscale keeps text edges neutral across native Wayland and scaled clients.
  fonts.fontconfig = {
    antialias = true;
    hinting = {
      enable = true;
      style = "slight";
    };
    subpixel = {
      rgba = "none";
      lcdfilter = "default";
    };
  };

  # The aggregate includes developer fonts with limited grants. Keep it out of
  # the default installation until permission for the intended use is reviewed.
  fonts.packages = lib.optionals config.typography.restrictedFonts.enable [
    self.packages.${pkgs.stdenv.hostPlatform.system}.apple-fonts
  ];
}
