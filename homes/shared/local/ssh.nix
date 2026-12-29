# Client configuration common to the personal workstations. Each home adds its
# peers, forge users and platform agent integration.
{ config, lib, ... }:
let
  inherit (config.home) homeDirectory;
  runtimeFiles = (config.nixSeal.secrets or { }) // (config.nixSeal.templates or { });
  includeCornell =
    if builtins.hasAttr "cornell-net-id-ssh-config" runtimeFiles then
      { Include = runtimeFiles."cornell-net-id-ssh-config".path; }
    else
      { };
  signingIdentity = "${homeDirectory}/.ssh/id_ed25519_git_signing";
  sshIdentity = [ "${homeDirectory}/.ssh/id_ed25519" ];
  remoteTerm.SetEnv.TERM = "xterm-256color";
in
{
  programs = {
    git.signing.key = "${signingIdentity}.pub";
    ssh.keychainIdentities.git-signing-key = {
      path = signingIdentity;
      label = "Git signing identity";
      secretAttributes = {
        application = "nix-conf";
        credential = "git-signing";
      };
    };

    ssh.settings = {
      # Servers
      ugclinux = {
        HostName = "ugclinux.cs.cornell.edu";
      }
      // remoteTerm
      // includeCornell;

      # NERSC
      # https://docs.nersc.gov/connect/vscode/
      "dtn*.nersc.gov perlmutter*.nersc.gov *.nersc.gov" = {
        IdentitiesOnly = true;
        IdentityFile = sshIdentity;
        LogLevel = "QUIET";
      }
      // remoteTerm
      // includeCornell;
      "nid??????" = {
        HostName = "%h";
        IdentitiesOnly = true;
        IdentityFile = sshIdentity;
        LogLevel = "QUIET";
        # Compute-node names are dynamic, but TOFU still prevents a silently
        # changed host key from being accepted after the first connection.
        StrictHostKeyChecking = "accept-new";
        ProxyJump = "perlmutter.nersc.gov";
      }
      // remoteTerm
      // includeCornell;

      # Git
      "github.com gist.github.com ssh.github.com" = {
        IdentitiesOnly = true;
        IdentityFile = [ "${homeDirectory}/.ssh/id_ed25519_github" ];
        ControlPath = lib.mkForce "${homeDirectory}/.ssh/cm/github-workstation-%C";
      };
    };
  };
}
