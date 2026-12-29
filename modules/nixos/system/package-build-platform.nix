{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.system.packageBuild;
in
{
  options.system.packageBuild = {
    buildSystem = lib.mkOption {
      type = lib.types.str;
      default = pkgs.stdenv.buildPlatform.system;
      defaultText = lib.literalExpression "pkgs.stdenv.buildPlatform.system";
      example = "x86_64-linux";
      description = ''
        System that compiles the packages which feature modules rebuild. Set it
        for a target that is evaluated natively but built under emulation, so
        those packages are cross compiled by the faster machine instead.
      '';
    };

    pkgs = lib.mkOption {
      type = lib.types.pkgs;
      readOnly = true;
      default =
        if cfg.buildSystem == pkgs.stdenv.buildPlatform.system then
          pkgs
        else
          import inputs.nixpkgs (
            import ../../../flake/platform-args.nix {
              inherit (cfg) buildSystem;
              hostSystem = pkgs.stdenv.hostPlatform.system;
            }
          );
      defaultText = lib.literalMD "`pkgs`, or a cross package set when `buildSystem` differs";
      description = "Host system packages compiled on {option}`system.packageBuild.buildSystem`.";
    };
  };
}
