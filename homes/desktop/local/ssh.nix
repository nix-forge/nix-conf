{
  config,
  myLib,
  pkgs,
  ...
}:
let
  inherit (config.home) homeDirectory;
  gitIdentity = {
    User = "git";
    IdentitiesOnly = true;
    IdentityFile = [ "${homeDirectory}/.ssh/id_ed25519" ];
  };
  macbookSshProxy = import ../../../hosts/shared/local/macbook-ssh-proxy.nix { inherit pkgs myLib; };
in
{
  imports = [ ../../shared/local/ssh.nix ];

  # The desktop uses its GNOME Keyring-backed SSH agent. Agent integration is
  # personal, so it stays out of the shared client policy.
  programs.ssh.settings."*".AddKeysToAgent = "yes";
  programs.ssh.keychainIdentities.github-ssh-key = {
    path = "${homeDirectory}/.ssh/id_ed25519_github";
    label = "GitHub SSH identity";
    secretAttributes = {
      application = "nix-conf";
      credential = "github-ssh";
    };
  };

  programs.ssh.settings = {
    "macbook macbook-pro-m4" = {
      HostName = config.site.network.macbook.mdnsName;
      HostKeyAlias = "macbook";
      ProxyCommand = "${macbookSshProxy} %p";
      ProxyUseFdpass = "yes";
      User = config.home.username;
      IdentitiesOnly = true;
      StrictHostKeyChecking = "yes";
      KexAlgorithms = config.site.network.sshKeyExchange;
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      # Codex's verbose SSH probes wait for pipe closure. A persistent master
      # retains stderr after the probe exits, causing connection timeouts.
      ControlMaster = "no";
      ControlPath = "none";
    };
    "Match originalhost macbook,macbook-pro-m4 user root" = {
      IdentityFile = [ "${homeDirectory}/.ssh/id_ed25519_macbook_deploy" ];
      AddKeysToAgent = "no";
    };
    "Match originalhost macbook,macbook-pro-m4 user !root,*" = {
      IdentityFile = [ "${homeDirectory}/.ssh/id_ed25519" ];
    };

    # Git
    "github.com gist.github.com ssh.github.com".User = "git";

    "github.coecis.cornell.edu" = gitIdentity // {
      HostName = "github.coecis.cornell.edu";
    };

    "gitlab.cs.cornell.edu" = gitIdentity // {
      HostName = "gitlab.cs.cornell.edu";
    };
  };
}
