{ pkgs, ... }:
let
  postgresql = pkgs.postgresql_16.withPackages (extensions: [ extensions.plpgsql_check ]);
in
{
  home.packages = [
    postgresql
    pkgs.squawk
  ];
}
