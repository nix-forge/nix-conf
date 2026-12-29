{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cmsMapper = "nix-seal-cms-1024";
  cmsDevice = "/dev/mapper/${cmsMapper}";
  cmsMount = "/var/lib/nix-seal/cms-storage/unlocked-1024";
in
{
  imports = [ ../../../shared/local/secrets-owner.nix ];

  services.nix-seal-volume-unlock = {
    enable = true;
    uuid = "cb503528-c2fd-451c-b6e2-f39490bf6fd9";
    mountPoint = cmsMount;
    image = "/var/lib/nix-seal/cms-storage/identity-1024.luks";
    mapper = cmsMapper;
    sshRecovery = {
      keySlot = 1;
      sourceAddress = config.site.network.desktopTrustedAddress;
      publicKey = lib.removeSuffix "\n" (builtins.readFile ./keys/nix-seal-recovery-mldsa87.pub);
    };
  };

  nixSeal = {
    # The key is on the volume that nix-seal-unlock opens after boot.
    deferred = true;
    identity = "${cmsMount}/target.key";
    # Compile with the build host's native toolchain.
    package = config.system.packageBuild.pkgs.callPackage "${inputs.nix-seal}/nix/package.nix" { };
    # The same DNS-only credential as homelab-cloudflare-dns-token. Set both
    # after it is rotated.
    secrets.cloudflare-dns-token = { };
    secrets.homebridge-ui-username = {
      restartUnits = [ "homebridge.service" ];
    };
    secrets.homebridge-ui-password = {
      restartUnits = [ "homebridge.service" ];
    };
    secrets.scrypted-ui-username = {
      restartUnits = [ "scrypted.service" ];
    };
    secrets.scrypted-ui-password = {
      restartUnits = [ "scrypted.service" ];
    };
  };
  fileSystems.${cmsMount} = {
    device = cmsDevice;
    fsType = "ext4";
    options = [
      "noauto"
      "ro"
      "noload"
      "nodev"
      "nosuid"
      "noexec"
    ];
  };
  environment.systemPackages = [ pkgs.cryptsetup ];
  systemd.services = {
    homebridge.wantedBy = lib.mkForce [ "nix-seal.service" ];
    scrypted.wantedBy = lib.mkForce [ "nix-seal.service" ];
    scrypted-plugins.wantedBy = lib.mkForce [ "nix-seal.service" ];
  };
  systemd.timers."acme-renew-${config.site.network.homelabDomain}".wantedBy = lib.mkForce [
    "nix-seal.service"
  ];
}
