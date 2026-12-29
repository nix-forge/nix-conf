{ lib, pkgs, ... }:
let
  package = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.wootility-bin else pkgs.wootility;
in
{
  home.packages = lib.optional (lib.meta.availableOn pkgs.stdenv.hostPlatform package) package;
}
