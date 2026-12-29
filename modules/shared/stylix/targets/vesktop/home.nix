{
  homeManager = { config, lib, ... }: {
    key = "nix-conf/stylix/vesktop/homeManager";
    imports = [ (import ../../profile.nix).homeManager ];
    _file = __curPos.file;
    config =
      lib.mkIf
        (
          config.stylix.enable
          && config.stylix.targets.vesktop.enable
          && config.stylix.targets.vesktop.fonts.enable
          && config.programs.vesktop.enable
        )
        {
          # Upstream's color rules read the font from --font, which nothing sets,
          # so Discord falls back to its own face over the font rules above them.
          programs.vesktop.vencord.themes.stylix = lib.mkAfter ''
            :root {
              --font: ${builtins.toJSON config.stylix.fonts.sansSerif.name}, sans-serif;
            }
          '';
        };
  };
}
