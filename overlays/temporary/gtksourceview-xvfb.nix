{ lib, ... }: {
  reason = "Xvfb resets between GTK test clients and races the next client.";
  upstream = "https://github.com/NixOS/nixpkgs/pull/566623";
  removal = "The upstream check keeps Xvfb alive between test clients.";
  evidence = [ "https://github.com/nix-forge/nix-conf/actions/runs/38318398666/job/115040557870" ];
  reviewedSources = {
    "pkgs/development/libraries/gtksourceview/4.x.nix" =
      "e76e0eff2f694465197b5974b509740226570be9f89758b45df96975d2164104";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      checkPhase =
        if !(lib.hasInfix "xvfb-run -s '" old.checkPhase) then
          throw "gtksourceview-xvfb: upstream checkPhase changed; review the temporary fix"
        else
          lib.replaceStrings [ "xvfb-run -s '" ] [ "xvfb-run -s '-noreset " ] old.checkPhase;
    });
}
