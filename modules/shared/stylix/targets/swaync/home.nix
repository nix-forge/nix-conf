{
  homeManager =
    {
      config,
      lib,
      pkgs,
      options,
      ...
    }:
    let
      colors = config.lib.stylix.colors.withHashtag;
    in
    {

      key = "nix-conf/stylix/swaync/homeManager";

      imports = [ (import ../../profile.nix).homeManager ];

      _file = __curPos.file;

      config = lib.optionalAttrs (options ? desktop.notifications) (
        lib.mkIf
          (config.stylix.enable && config.stylix.targets.swaync.enable && config.desktop.notifications.enable)
          {

            xdg.configFile."swaync/style.css".source = pkgs.replaceVarsWith {
              name = "swaync-desktop-style";
              src = ./swaync-style.css.in;
              postCheck = ''
                ${lib.getExe pkgs.buildPackages.workstation-runtime.gtkCssChecker} "$target"
              '';
              replacements = {
                font = builtins.toJSON config.stylix.fonts.sansSerif.name;
                inherit (colors)
                  base00
                  base01
                  base02
                  base03
                  base04
                  base05
                  base08
                  base0B
                  base0D
                  ;
              };
            };
          }
      );
    };
}
