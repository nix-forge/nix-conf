{
  render =
    { pkgs, colors }:
    let
      palette = (import ./palette.nix).render { inherit colors; };
      rawPalette = pkgs.writeText "noctalia-stylix-palette-input.json" (builtins.toJSON palette);
    in
    pkgs.runCommand "noctalia-stylix-palette.json" { } ''
      ${pkgs.lib.getExe pkgs.buildPackages.workstation-runtime.preparePalette} ${rawPalette} "$out"
    '';
}
