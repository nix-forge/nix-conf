# The public provisioning payload for the guest and the fingerprint over it.
{
  config,
  lib,
  myLib,
  pkgs,
  windowsPartitionMiB,
  normalizedIsoSha256,
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;

  baselineVersion = "5";
  baselinePolicy = import ./.baseline.nix { inherit lib cfg; };
  guestBaseline = (pkgs.formats.json { }).generate "${cfg.name}-Baseline.json" (
    baselinePolicy // { inherit recipeFingerprint; }
  );
  answerTemplateSource = builtins.readFile ./templates/Autounattend.xml.in;
  bootstrapTemplateSource = builtins.readFile ./templates/Bootstrap.ps1.in;
  baselineTestSource = builtins.readFile ./templates/Test-Baseline.ps1.in;

  # This deliberately excludes private provisioning data and credentials. It
  # lets the host distinguish a PASS from the currently declared public recipe
  # from a stale PASS left by an older configuration.
  recipeFingerprint = builtins.hashString "sha256" (
    builtins.toJSON {
      schema = "managed-windows-vm-recipe-v1";
      sources = {
        answer = answerTemplateSource;
        bootstrap = bootstrapTemplateSource;
        test = baselineTestSource;
      };
      configuration = {
        inherit baselinePolicy baselineVersion;
        administrator = { inherit (cfg.administrator) name; };
        inherit (cfg) computerName diskSerial;
        baseline = { inherit (cfg.baseline) profile; };
        installation = {
          inherit (cfg.installation)
            editionId
            imageName
            locale
            release
            timeZone
            ;
          isoSha256 = normalizedIsoSha256;
        };
        management = {
          guestAddress = managementGuestAddress;
          hostAddress = managementHostAddress;
        };
        inherit windowsPartitionMiB;
      };
    }
  );

  managementNetwork = workstation.networks.${cfg.managementNetwork};
  managementHostAddress = "${managementNetwork.ipv4Prefix}.1";
  managementGuestAddress = "${managementNetwork.ipv4Prefix}.${
    toString managementNetwork.reservations.${cfg.name}.address
  }";

  answerTemplate = pkgs.writeText "${cfg.name}-Autounattend.xml.in" (
    builtins.replaceStrings
      [
        "__ADMINISTRATOR_NAME__"
        "__COMPUTER_NAME__"
        "__IMAGE_NAME__"
        "__LOCALE__"
        "__TIME_ZONE__"
        "__WINDOWS_PARTITION_MIB__"
      ]
      [
        cfg.administrator.name
        cfg.computerName
        (lib.escapeXML cfg.installation.imageName)
        cfg.installation.locale
        (lib.escapeXML cfg.installation.timeZone)
        (toString windowsPartitionMiB)
      ]
      answerTemplateSource
  );

  writePowerShell = myLib.writers.writePowerShell {
    inherit pkgs;
    # These are private unattended provisioning steps. Offering WhatIf for
    # individual helpers would imply a dry run while other steps still mutate.
    excludeRules = [ "PSUseShouldProcessForStateChangingFunctions" ];
  };

  bootstrapScript = writePowerShell "${cfg.name}-Bootstrap.ps1" (
    builtins.replaceStrings
      [
        "__ADMINISTRATOR_NAME__"
        "__BASELINE_VERSION__"
        "__BASELINE_PROFILE__"
        "__MANAGEMENT_GUEST_ADDRESS__"
        "__MANAGEMENT_HOST_ADDRESS__"
        "__RECIPE_FINGERPRINT__"
        "__WINDOWS_RELEASE__"
      ]
      [
        cfg.administrator.name
        baselineVersion
        cfg.baseline.profile
        managementGuestAddress
        managementHostAddress
        recipeFingerprint
        cfg.installation.release
      ]
      bootstrapTemplateSource
  );

  baselineTest = writePowerShell "${cfg.name}-Test-Baseline.ps1" (
    builtins.replaceStrings
      [
        "__ADMINISTRATOR_NAME__"
        "__BASELINE_PROFILE__"
        "__EDITION_ID__"
        "__MANAGEMENT_GUEST_ADDRESS__"
        "__MANAGEMENT_HOST_ADDRESS__"
        "__RECIPE_FINGERPRINT__"
        "__WINDOWS_RELEASE__"
      ]
      [
        cfg.administrator.name
        cfg.baseline.profile
        cfg.installation.editionId
        managementGuestAddress
        managementHostAddress
        recipeFingerprint
        cfg.installation.release
      ]
      baselineTestSource
  );
in
{
  inherit
    answerTemplate
    bootstrapScript
    baselineTest
    guestBaseline
    recipeFingerprint
    ;
}
