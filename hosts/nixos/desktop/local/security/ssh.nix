{ config, lib, ... }: {
  programs.ssh.extraConfig = ''
    Host macbook macbook-pro-m4 ${config.site.network.raspberryPi.serverAddress}
      KexAlgorithms ${config.site.network.sshKeyExchange}
    Host *
  '';

  # Keep the SSH host pin independent of the MacBook's nix-seal recipient.
  # The stable alias preserves verification across DHCP address changes.
  programs.ssh.knownHosts.macbook = {
    hostNames = [ "macbook" ];
    publicKey = lib.removeSuffix "\n" (builtins.readFile config.site.keys.macbook.host);
  };

  # This physical desktop is administered from trusted private networks only.
  # Keep its reachability adjacent to other host-local operational choices;
  # shared policy must not assume a port, account list, or deployment scheme.
  services.openssh = {
    ports = [ 22 ];
    openFirewall = false;
    startWhenNeeded = false;

    settings = {
      KexAlgorithms = [ config.site.network.sshKeyExchange ];
      AllowUsers = [
        config.system.primaryUser
        "root"
      ];

      # NH activates this NixOS host through a restricted root public
      # key.  `prohibit-password` keeps that non-interactive recovery path
      # available while rejecting root password and keyboard-interactive login.
      # The root key itself carries OpenSSH's `restrict` option; normal human
      # administration uses the primary account.
      PermitRootLogin = "prohibit-password";

      # This workstation is administered by one person, not a shared NAT.
      # Keep the per-source admission limit local because it can be too strict
      # for a multi-user server behind a single source address.
      PerSourceMaxStartups = 3;
    };
  };

  services.sshPostQuantum = {
    enable = true;
    port = config.site.network.postQuantumSshPort;
    authorizedKeys.root = [
      "restrict ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.macbook.desktopDeployMlDsa)}"
    ];
  };
}
