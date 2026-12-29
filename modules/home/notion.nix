{ lib, pkgs, ... }: {
  home.packages = lib.optional (lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.notion-app) pkgs.notion-app;
}
