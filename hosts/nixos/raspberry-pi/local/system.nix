{
  config,
  lib,
  pkgs,
  ...
}:
let
  managementClientCIDRs = config.site.network.raspberryPi.adminClientCIDRs;
  postQuantumSshPort = config.services.sshPostQuantum.port;
  managementKeys = [
    (builtins.readFile config.site.keys.desktop.raspberryPiAdmin)
    (builtins.readFile config.site.keys.macbook.raspberryPiAdmin)
  ];
  backupExport = pkgs.writeShellApplication {
    name = "pi-service-backup-export";
    runtimeInputs = [ pkgs.gnutar ];
    text = ''
      if [[ "''${SSH_ORIGINAL_COMMAND:-}" != "backup" ]]; then
        exit 1
      fi
      exec tar --exclude=homebridge/backups --exclude=homebridge/homebridge.log \
        -C /var/lib -cf - homebridge scrypted
    '';
  };
in
{
  system.stateVersion = "26.05";
  time = { inherit (config.site) timeZone; };
  boot.loader.raspberry-pi.bootloader = "uboot";
  boot.loader.generic-extlinux-compatible.configurationLimit = 5;
  boot.initrd.availableKernelModules = [
    "mmc_block"
    "sdhci_iproc"
    "genet"
  ];
  boot.swraid.enable = false;
  hardware.bluetooth.enable = false;
  networking = {
    nftables.enable = true;
    usePredictableInterfaceNames = false;
    useDHCP = false;
    useNetworkd = true;
    wireless.enable = false;
    firewall = {
      enable = true;
      # Scope management to client networks and match mDNS destinations
      # explicitly. IPv6 router advertisements must not make SSH reachable
      # from the public internet.
      sourceScopedRules = {
        ssh = {
          interfaces = [ "eth0" ];
          sources = managementClientCIDRs;
          tcpPorts = [ 22 ];
          comment = "Pi SSH management";
        };
        ssh-ml-dsa = {
          interfaces = [ "eth0" ];
          sources = [ config.site.network.desktopTrustedAddress ];
          tcpPorts = [ postQuantumSshPort ];
          comment = "Pi ML-DSA management and backup";
        };
      };
      extraInputRules = lib.mkAfter ''
        iifname "eth0" ip daddr 224.0.0.251 udp dport 5353 accept comment "Pi IPv4 mDNS"
        iifname "eth0" ip6 daddr ff02::fb udp dport 5353 accept comment "Pi IPv6 mDNS"
      '';
    };
  };
  systemd.network.networks."10-ethernet" = {
    matchConfig.Name = "eth0";
    networkConfig = {
      DHCP = "yes";
      IPv6AcceptRA = true;
      # Avahi owns mDNS advertisement and plugin discovery on this interface.
      MulticastDNS = false;
    };
    linkConfig.RequiredForOnline = "routable";
  };
  systemd.services.systemd-networkd.stopIfChanged = false;
  systemd.services.systemd-resolved.stopIfChanged = false;
  services.resolved.enable = true;
  services.avahi = {
    enable = true;
    openFirewall = false;
    nssmdns4 = true;
    settings = {
      server = {
        allow-interfaces = [ "eth0" ];
        # HomeKit accepts only Trusted IPv4 clients at the host firewall.
        # Advertise addresses that those clients can reach.
        use-ipv6 = false;
      };
      publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
        publish-aaaa-on-ipv4 = false;
      };
    };
  };
  users.mutableUsers = false;
  users.users = {
    ${config.system.primaryUser} = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keys = managementKeys;
      hashedPassword = "!";
    };
    root.openssh.authorizedKeys.keys = managementKeys;
  };
  security.sudo.wheelNeedsPassword = false;
  services.openssh.settings = {
    KexAlgorithms = [ config.site.network.sshKeyExchange ];
    PermitRootLogin = "prohibit-password";
    AllowUsers = [
      config.system.primaryUser
      "root"
    ];
  };
  services.sshPostQuantum = {
    enable = true;
    port = config.site.network.postQuantumSshPort;
    authorizedKeys.root = [
      "restrict ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.desktop.raspberryPiDeployMlDsa)}"
      "restrict,command=\"${lib.getExe backupExport}\" ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.desktop.raspberryPiBackupMlDsa)}"
    ];
  };
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      trusted-users = [ "root" ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
      persistent = true;
    };
  };
  services.journald.settings.Journal = {
    SystemMaxUse = "128M";
    RuntimeMaxUse = "32M";
    MaxRetentionSec = "14day";
    # Under the size cap a log storm evicts the history that explains it. Bound
    # each unit's burst instead; journald records how many messages it dropped.
    RateLimitIntervalSec = "30s";
    RateLimitBurst = 1000;
  };
  systemd.coredump.enable = false;
  # Manuals are read on the workstations. man-db follows documentation.man.enable
  # rather than documentation.enable, so both are needed.
  documentation.enable = false;
  documentation.man.enable = false;
  environment.systemPackages = with pkgs; [
    htop
    curl
    dix # NH compares closures on the remote target.
  ];
  assertions = [
    {
      assertion = config.boot.loader.raspberry-pi.variant == "4";
      message = "This host targets the verified Raspberry Pi 4.";
    }
    {
      assertion = !config.services.avahi.settings.reflector.enable-reflector;
      message = "Cross-VLAN mDNS belongs to the gateway, not the Pi.";
    }
  ];
}
