{
  homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      colors = config.lib.stylix.colors.withHashtag;
      inherit (config.stylix.targets.hyprshell) glassMask;
      glass = glassMask != null;
    in
    {
      key = "nix-conf/stylix/hyprshell/homeManager";
      imports = [ (import ../../profile.nix).homeManager ];
      _file = __curPos.file;
      options.stylix.targets.hyprshell = {
        enable = config.lib.stylix.mkEnableTarget "Hyprshell" true;
        glassMask = lib.mkOption {
          type = lib.types.nullOr lib.types.float;
          default = null;
          description = ''
            Alpha of the black key a compositor plugin replaces with glass, or null to
            paint the switcher opaque.
          '';
        };
      };
      config =
        lib.mkIf
          (config.stylix.enable && config.stylix.targets.hyprshell.enable && config.services.hyprshell.enable)
          {
            services.hyprshell = {
              style = pkgs.replaceVarsWith {
                src = ./hyprshell.css.in;
                postCheck = ''
                  ${lib.getExe pkgs.buildPackages.workstation-runtime.gtkCssChecker} "$target"
                '';
                replacements = {
                  inherit (colors) base05;
                  panel = if glass then "rgba(0, 0, 0, ${toString glassMask})" else colors.base00;
                  panelBorder = if glass then "none" else "1px solid ${colors.base03}";
                  item = if glass then "transparent" else colors.base01;
                  selected = if glass then "rgba(255, 255, 255, 0.17)" else colors.base02;
                  selectedBorder = if glass then "transparent" else colors.base04;
                  font = builtins.toJSON config.stylix.fonts.sansSerif.name;
                  fontSize = config.stylix.fonts.sizes.desktop;
                };
              };
            };
          };
    };
}
