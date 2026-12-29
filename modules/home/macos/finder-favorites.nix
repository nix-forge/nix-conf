{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.macos.finderFavorites;

  # The language mode follows the compiler; swiftc alone would stay on 5.
  sync =
    pkgs.runCommandCC "finder-favorites"
      {
        strictDeps = true;
        nativeBuildInputs = [ pkgs.swift ];
        meta.mainProgram = "finder-favorites";
      }
      ''
        mkdir -p "$out/bin"
        swiftc -target ${pkgs.stdenv.hostPlatform.swift.triple} \
          -swift-version ${lib.versions.major pkgs.swift.version} \
          -warnings-as-errors -parse-as-library -O \
          ${./finder-favorites.swift} -o "$out/bin/finder-favorites"
      '';
in
{
  options.macos.finderFavorites = {
    enable = lib.mkEnableOption "declarative Finder sidebar Favorites";

    entries = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "/.*");
      example = lib.literalExpression ''[ "/Applications" config.xdg.userDirs.download ]'';
      description = ''
        The complete Favorites list, in order, as absolute directory paths.
        Activation removes every other row, including ones added in Finder.
        Disabling the module leaves the last list in place.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      (lib.hm.assertions.assertPlatform "macos.finderFavorites" pkgs lib.platforms.darwin)
      {
        assertion = lib.allUnique cfg.entries;
        message = "macos.finderFavorites.entries must not repeat a directory.";
      }
    ];

    # Apple deprecated the only Favorites API, so a failure must not stop activation.
    home.activation.syncFinderFavorites =
      lib.hm.dag.entryAfter [ "linkGeneration" "createXdgUserDirectories" ]
        ''
          run ${lib.getExe sync} ${lib.escapeShellArgs cfg.entries} ||
            warnEcho "Finder Favorites do not match the configuration."
        '';
  };
}
