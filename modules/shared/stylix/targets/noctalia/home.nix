{
  homeManager =
    {
      config,
      lib,
      pkgs,
      self,
      system,
      options,
      ...
    }:
    let
      cfg = config.desktop.noctalia;
      target = config.stylix.targets.noctalia;
      colors = config.lib.stylix.colors.withHashtag;
      darkAppIcons = self.packages.${system}.noctalia-dark-app-icons.override {
        inherit (cfg.darkAppIcons) nativeArtwork;
        # GTK and Qt applications show the same symbols as the shell.
        symbolicIcons = "${self.packages.${system}.noctalia-compact-controls.symbols}/icons";
      };
      shellPalette = (import ./mk-palette.nix).render { inherit pkgs colors; };
    in
    {
      key = "nix-conf/stylix/noctalia/homeManager";
      imports = [ (import ../../profile.nix).homeManager ];
      _file = __curPos.file;
      options.stylix.targets.noctalia.custom.enable = lib.mkEnableOption "the desktop Noctalia theme" // {
        default = true;
      };
      config = lib.optionalAttrs (options ? desktop.noctalia) (
        lib.mkIf (config.stylix.enable && cfg.enable) (
          lib.mkMerge [
            (lib.mkIf (config.stylix.icons.enable && cfg.darkAppIcons.enable) {
              # GTK, Qt, and the shell all resolve names from the same theme.
              stylix.icons = {
                package = lib.mkForce darkAppIcons;
                dark = lib.mkForce darkAppIcons.iconThemeName;
                light = lib.mkForce darkAppIcons.iconThemeName;
              };
              home.packages = darkAppIcons.fallbackIconThemes;
              xdg.dataFile."icons/${darkAppIcons.iconThemeName}".source =
                "${darkAppIcons}/share/icons/${darkAppIcons.iconThemeName}";
            })
            (lib.mkIf (target.enable && target.custom.enable) {
              # This target owns the full native palette and visual baseline. Leave
              # upstream available through custom.enable = false, without replacing code.
              stylix.targets.noctalia = {
                colors.enable = lib.mkDefault false;
                fonts.enable = lib.mkDefault false;
                opacity.enable = lib.mkDefault false;
                polarity.enable = lib.mkDefault false;
                image.enable = lib.mkDefault false;
              };
              programs.noctalia = {
                customPalettes.Stylix = shellPalette;
                settings = lib.mkMerge [
                  ((import ./settings.nix).render {
                    inherit lib;
                    font = config.stylix.fonts.sansSerif.name;
                    fontSizes = config.stylix.fonts.sizes;
                    paletteName = "Stylix";
                  })
                  {
                    dock = lib.mkIf cfg.dock.enable {
                      icon_size = 42;
                      magnification_scale = 1.12;
                      show_instance_count = false;
                      auto_hide_reveal_delay_ms = 150;
                      active_opacity = 1.0;
                      inactive_opacity = 1.0;
                      active_scale = 1.0;
                      inactive_scale = 1.0;
                      main_axis_padding = 14;
                      cross_axis_padding = 8;
                      item_spacing = 5;
                      background_opacity = lib.mkDefault 0.82;
                      border = "#ffffff30";
                      border_width = lib.mkDefault 1.0;
                      radius = 24;
                      margin_edge = 5;
                      shadow = false;
                    };
                  }
                ];
              };
            })
          ]
        )
      );
    };
}
