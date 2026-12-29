{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  cfg = config.services.sshPostQuantum;
  policy = myLib.ssh.postQuantum;
  ssh = policy.package pkgs;
  daemon = "${ssh}/sbin/sshd";
  serviceName = "ssh-post-quantum";
  state = "/var/db/${serviceName}";
  hostKey = "${state}/host";
  # sshd reads authorization files as the target account and checks every
  # ancestor, so they cannot live below the root-only state directory. macOS
  # also has a group writable /var/run, which StrictModes rejects.
  keyDirectory = "${state}-authorized-keys";
  users = builtins.attrNames cfg.authorizedKeys;
  allowedUsers =
    if cfg.allowFrom == [ ] then
      users
    else
      lib.concatMap (user: map (source: "${user}@${source}") cfg.allowFrom) users;
  authorizedKeys = lib.mapAttrs (
    name: keys: pkgs.writeText "ssh-post-quantum-keys-${name}" (lib.concatLines keys)
  ) cfg.authorizedKeys;
  serverConfig = pkgs.writeText "ssh-post-quantum.conf" ''
    AddressFamily ${cfg.addressFamily}
    Port ${toString cfg.port}
    PidFile ${state}/sshd.pid
    HostKey ${hostKey}
    AuthorizedKeysFile ${keyDirectory}/%u
    AllowUsers ${lib.concatStringsSep " " allowedUsers}
    SetEnv PATH=/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin
    ${policy.serverPolicy}
  '';
  start = pkgs.writeShellScript serviceName ''
    set -eu
    umask 077
    /usr/bin/install -d -m 0700 -o root -g wheel ${state}
    # Rebuild the directory so that removed accounts lose access.
    /bin/rm -rf ${keyDirectory}
    /usr/bin/install -d -m 0755 -o root -g wheel ${keyDirectory}
    ${lib.concatStrings (
      lib.mapAttrsToList (name: keys: ''
        /usr/bin/install -m 0644 -o root -g wheel ${keys} ${lib.escapeShellArg "${keyDirectory}/${name}"}
      '') authorizedKeys
    )}
    if [ ! -e ${hostKey} ]; then
      ${policy.generateHostKey ssh hostKey}
    fi
    ${daemon} -t -f ${serverConfig}
    exec ${daemon} -D -e -f ${serverConfig}
  '';
in
{
  options.services.sshPostQuantum = import ../../nixos/services/.ssh-post-quantum-options.nix lib // {
    allowFrom = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "192.0.2.10" ];
      description = ''
        Source addresses or patterns every authorized account is restricted to.
        An empty list accepts any source that reaches the listener, which the
        macOS application firewall does not limit.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.port != null;
        message = "Set services.sshPostQuantum.port to the TCP port of the ML-DSA SSH listener.";
      }
      {
        assertion = users != [ ];
        message = "ML-DSA SSH requires explicitly authorized local users.";
      }
      {
        assertion = cfg.port != 22 || config.services.openssh.enable == false;
        message = "The ML-DSA SSH listener and Apple's OpenSSH listener must use distinct ports.";
      }
    ];

    launchd.daemons.${serviceName} = {
      # `command` waits for the Nix store. launchd starts this before the store
      # is mounted, and does not retry a program that it could not find.
      command = "${start}";
      serviceConfig = {
        RunAtLoad = true;
        KeepAlive = true;
        AbandonProcessGroup = true;
        ThrottleInterval = 10;
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      # The firewall associates connections with the resolved executable path.
      sshdExecutable="$(/bin/realpath ${daemon})"
      /usr/libexec/ApplicationFirewall/socketfilterfw --add "$sshdExecutable"
      /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp "$sshdExecutable"
    '';
  };
}
