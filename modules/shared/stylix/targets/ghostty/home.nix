{
  homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.stylix.targets.ghostty;
      # Drawn for the glass of the Linux desktop. macOS keeps its own window.
      linux = pkgs.stdenv.hostPlatform.isLinux;
      # Normal colours share one lightness and bright ones another (OKLCH 0.74 and
      # 0.84), so none glares or sinks. Black and grey stay visible on dark glass.
      ansi = [
        "#3b4046"
        "#f28885"
        "#6dc17b"
        "#cfa43a"
        "#6baffa"
        "#cd90e0"
        "#5ebdb9"
        "#d3d6da"
        "#949aa3"
        "#ffb1ad"
        "#9ddda6"
        "#e8c67d"
        "#9bcfff"
        "#e6b6f5"
        "#8adcd8"
        "#ffffff"
      ];
    in
    {
      key = "nix-conf/stylix/ghostty/homeManager";
      imports = [ (import ../../profile.nix).homeManager ];
      _file = __curPos.file;
      options.stylix.targets.ghostty.custom.enable = lib.mkEnableOption "the desktop Ghostty styling" // {
        default = true;
      };
      config =
        lib.mkIf (config.stylix.enable && cfg.enable && cfg.custom.enable && config.programs.ghostty.enable)
          {
            programs.ghostty.settings = lib.mkMerge [
              (lib.mkIf cfg.fonts.enable {
                # Let Ghostty choose text/emoji presentation and the platform fallback,
                # including Apple Color Emoji on macOS. An explicit Noto emoji family
                # also shrinks nom's one-cell text stopwatch on Linux.
                font-family = lib.mkForce [ config.stylix.fonts.monospace.name ];

              })
              (lib.mkIf linux {
                window-padding-x = 14;
                # The title bar already leaves room above the text.
                window-padding-y = "4,10";
                adjust-cell-height = "8%";
                cursor-style = "bar";
                unfocused-split-opacity = 0.75;
              })
              (lib.mkIf (cfg.colors.enable && !linux) {
                # Stylix uses base02 for selections, which is nearly black in Carbon
                # Neon. Use the accent with dark text to make selected ranges visible.
                selection-background = config.appearance.palette.accent;
                selection-foreground = config.appearance.palette.surface;
              })
              (lib.mkIf (cfg.colors.enable && linux) {
                palette = lib.imap0 (index: color: "${toString index}=${color}") ansi;
                cursor-color = config.appearance.palette.accent;
                # One light ink: text shown in reverse would vanish in its own colour.
                selection-background = "#1f4a47";
                selection-foreground = "#ffffff";
                split-divider-color = "#3a3a3c";
                search-background = "#5c4a1c";
                search-foreground = "#ffffff";
                search-selected-background = "#e8c67d";
                search-selected-foreground = "#000000";
              })
            ];
          };
    };
}
