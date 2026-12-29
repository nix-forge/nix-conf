# `libvirtWorkstation.windowsVm`: one unattended Windows 11 guest. The parts are
# merged, not imported, to keep their list definitions in this module's place.
{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;
  inherit (lib) mkIf mkMerge;

  libvirtUri = "qemu:///system";
  qemuPackage = config.virtualisation.libvirtd.qemu.package;
  windowsPartitionMiB = cfg.resources.diskSizeGiB * 1024 - 1300;
  normalizedIsoSha256 = lib.toLower cfg.installation.isoSha256;

  inherit
    (import ../.artifacts.nix {
      inherit lib myLib pkgs;
      libvirtPackage = config.virtualisation.libvirtd.package;
    })
    mkControl
    validateXml
    ;
  inherit
    (import ./.recipe.nix {
      inherit
        config
        lib
        myLib
        pkgs
        windowsPartitionMiB
        normalizedIsoSha256
        ;
    })
    answerTemplate
    bootstrapScript
    baselineTest
    guestBaseline
    recipeFingerprint
    ;
  inherit
    (import ./.domain.nix {
      inherit
        config
        lib
        myLib
        pkgs
        validateXml
        qemuPackage
        ;
    })
    runtimeDefinition
    installerDefinition
    ;
in
{
  imports = [ ./.options.nix ];

  config = mkIf cfg.enable (mkMerge [
    (import ./.assertions.nix {
      inherit
        config
        lib
        pkgs
        windowsPartitionMiB
        ;
    })
    (import ./.host.nix {
      inherit
        config
        lib
        pkgs
        mkControl
        libvirtUri
        runtimeDefinition
        installerDefinition
        bootstrapScript
        baselineTest
        ;
    })
    (import ./.control.nix {
      inherit
        config
        lib
        pkgs
        mkControl
        libvirtUri
        qemuPackage
        normalizedIsoSha256
        answerTemplate
        bootstrapScript
        baselineTest
        guestBaseline
        recipeFingerprint
        runtimeDefinition
        installerDefinition
        ;
    })
  ]);
}
