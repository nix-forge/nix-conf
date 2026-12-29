{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.site.network) desktopTrustedAddress postQuantumSshPort raspberryPi;
in
{
  # Apple's 100-macos.conf includes its own KEX list. sshd uses the first
  # value, so install this policy before Apple's include.
  environment.etc."ssh/sshd_config.d/098-nix-conf-kex.conf".text = ''
    KexAlgorithms ${config.site.network.sshKeyExchange}
  '';
  environment.etc."ssh/ssh_config.d/098-nix-conf-kex.conf".text = ''
    Host desktop ${raspberryPi.serverAddress}
      KexAlgorithms ${config.site.network.sshKeyExchange}
    Host *
  '';

  services.sshPostQuantum = {
    enable = true;
    port = postQuantumSshPort;
    allowFrom = [ desktopTrustedAddress ];
    authorizedKeys.root = [
      "restrict ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.desktop.macbookDeployMlDsa)}"
    ];
  };
  environment.systemPackages = [ pkgs.workstation-runtime.macSource ];

  # Use Apple's launchd-managed server, with the desktop's existing key.
  services.openssh = {
    enable = true;
    extraConfig = ''
      AllowUsers ${config.system.primaryUser} root
      PermitRootLogin prohibit-password
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PermitEmptyPasswords no
      PubkeyAuthentication yes
      AuthenticationMethods publickey
      UsePAM yes
      AllowAgentForwarding no
      X11Forwarding no
      GatewayPorts no
      PermitTunnel no
      PermitUserEnvironment no
      Match User root
        DisableForwarding yes
        SetEnv PATH=/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
    '';
  };

  users.users.${config.system.primaryUser}.openssh.authorizedKeys.keys = [
    "${lib.removeSuffix "\n" (builtins.readFile config.site.keys.desktop.login)} ${config.system.primaryUser}@desktop"
  ];

  # A nix-darwin deployment runs arbitrary root activation code. Authorize
  # a dedicated deployment key directly for root and disable forwarding and
  # TTY access for this deployment credential.
  users.users.root.openssh.authorizedKeys.keys = [
    "restrict ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.desktop.macbookDeploy)} deployment-client"
  ];
}
