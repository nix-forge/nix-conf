{ pkgs, ... }:
let
  signer = pkgs.buildPackages.workstation-runtime.signSignalBundle;
in
{
  reason = "Stripping invalidates the Zoom vendor signature; Signal packaging leaves completed bundles unsealed.";
  upstream = "https://github.com/NixOS/nixpkgs/tree/7fd4004d0511991fff3a0524856a9be09e28c5f0/pkgs/by-name";
  removal = "The pinned recipes preserve the Zoom signature and seal the final Signal bundle with its required entitlements; all pass native strict deep verification.";
  reviewedSources = {
    "pkgs/by-name/si/signal-desktop" =
      "85deb8eb6feb242386b8e94e302ec1da9a1beb0feacb3f0687332fc6d4e8063c";
    "pkgs/by-name/zo/zoom-us" = "5a678c6e2d6a958c8e91e274ca7c4e20bd128567952aebc52cb3c26d26305eda";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      dontStrip = old.pname == "zoom" || (old.dontStrip or false);
      nativeBuildInputs =
        (old.nativeBuildInputs or [ ])
        ++ pkgs.lib.optionals (old.pname == "signal-desktop") [ pkgs.rcodesign ];
      postFixup =
        (old.postFixup or "")
        + pkgs.lib.optionalString (old.pname == "signal-desktop") ''
          ${pkgs.lib.getExe signer} "$out/Applications/Signal.app" "${old.src}/build"
        '';
      signalSignatureSigner = pkgs.lib.optionalString (old.pname == "signal-desktop") (
        pkgs.lib.getExe signer
      );
    });
}
