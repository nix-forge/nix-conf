{
  config,
  lib,
  pkgs,
  ...
}:
let
  supported = pkgs ? moonfin && lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.moonfin;
in
{
  home.packages = lib.optional supported pkgs.moonfin;

  assertions = lib.optionals (supported && pkgs.stdenv.hostPlatform.isDarwin) [
    {
      assertion = config.targets.darwin.copyApps.enable;
      message = "Moonfin on macOS requires a copied app bundle for LaunchServices.";
    }
  ];
}
