{ config, ... }:
let
  inherit (config.home) homeDirectory;
  runtimeFiles = (config.nixSeal.secrets or { }) // (config.nixSeal.templates or { });
  includeCornell =
    if builtins.hasAttr "cornell-net-id-ssh-config" runtimeFiles then
      { Include = runtimeFiles."cornell-net-id-ssh-config".path; }
    else
      { };
  gitIdentity = {
    IdentitiesOnly = true;
    IdentityFile = "${homeDirectory}/.ssh/id_ed25519";
  };
in
{
  imports = [ ../../shared/local/ssh.nix ];

  # UseKeychain is Apple's extension. Ignore it if a Nix-provided OpenSSH
  # client is selected, while the system client uses the macOS Keychain.
  programs.ssh = {
    extraOptionOverrides.IgnoreUnknown = "UseKeychain";
    settings = {
      "*" = {
        AddKeysToAgent = "yes";
        UseKeychain = "yes";
      };

      desktop = {
        HostName = config.site.network.desktopTrustedAddress;
        HostKeyAlias = "desktop";
        User = config.home.username;
        IdentitiesOnly = true;
        StrictHostKeyChecking = "yes";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        ForwardAgent = false;
        ForwardX11 = false;
        KexAlgorithms = config.site.network.sshKeyExchange;
        # Each peer connection verifies the host pin during a fresh handshake.
        ControlMaster = "no";
        ControlPath = "none";
      };
      "Match originalhost desktop user root" = {
        IdentityFile = "${homeDirectory}/.ssh/id_ed25519_desktop_deploy";
        AddKeysToAgent = "no";
      };
      "Match originalhost desktop user !root,*".IdentityFile = "${homeDirectory}/.ssh/id_ed25519";

      "github.coecis.cornell.edu gitlab.cs.cornell.edu" = {
        User = "git";
        IdentitiesOnly = true;
        IdentityFile = "${homeDirectory}/.ssh/id_ed25519";
      };

      "perlmutter-agent" = {
        HostName = "perlmutter.nersc.gov";
        User = null;
        IdentitiesOnly = true;
        IdentityFile = "${homeDirectory}/.ssh/id_ed25519";
        ForwardAgent = true;

        SetEnv = {
          TERM = "xterm-256color";
        };
        LogLevel = "QUIET";
      }
      // includeCornell;

      # The desktop omits these two settings. They are kept per home until the
      # difference is deliberately resolved.
      "nid??????" = {
        UserKnownHostsFile = "${homeDirectory}/.ssh/known_hosts_nersc_compute";
        UpdateHostKeys = "no";
      };

      "gitlab.com codeberg.org" = gitIdentity;
    };
  };
}
