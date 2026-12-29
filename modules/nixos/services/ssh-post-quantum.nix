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
  ssh = policy.package config.system.packageBuild.pkgs;
  users = builtins.attrNames cfg.authorizedKeys;
  authorizedKeys = pkgs.linkFarm "ssh-post-quantum-authorized-keys" (
    lib.mapAttrsToList (name: keys: {
      inherit name;
      path = pkgs.writeText "ssh-post-quantum-keys-${name}" (lib.concatLines keys);
    }) cfg.authorizedKeys
  );
  serviceName = "ssh-post-quantum";
  hostKey = "/var/lib/${serviceName}/host";
  runtime = "/run/${serviceName}";
  runtimeKeys = "${runtime}/authorized-keys";
  prepareKeys = pkgs.writeShellScript "ssh-post-quantum-keys" ''
    set -eu
    if [ ! -e "${hostKey}" ]; then
      ${policy.generateHostKey ssh hostKey}
    fi
    # PKIX's StrictModes checks every ancestor of the authorization file.
    # Copy the immutable public keys into the daemon's root-owned runtime tree.
    ${lib.getExe' pkgs.coreutils "install"} -d -m 0755 ${runtimeKeys}
    ${lib.concatMapStringsSep "\n" (user: ''
      ${lib.getExe' pkgs.coreutils "install"} -m 0644 -- ${lib.escapeShellArg "${authorizedKeys}/${user}"} ${lib.escapeShellArg "${runtimeKeys}/${user}"}
    '') users}
  '';
  serverConfig = pkgs.writeText "ssh-post-quantum.conf" ''
    AddressFamily ${cfg.addressFamily}
    Port ${toString cfg.port}
    PidFile ${runtime}/sshd.pid
    HostKey ${hostKey}
    AuthorizedKeysFile ${runtimeKeys}/%u
    AllowUsers ${lib.concatStringsSep " " users}
    MaxStartups 10:30:60
    ${policy.serverPolicy}
  '';
in
{
  imports = [ ../system/package-build-platform.nix ];

  options.services.sshPostQuantum = import ./.ssh-post-quantum-options.nix lib;

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.port != null;
        message = "Set services.sshPostQuantum.port to the TCP port of the ML-DSA SSH listener.";
      }
      {
        assertion = users != [ ] && lib.all (user: builtins.hasAttr user config.users.users) users;
        message = "ML-DSA SSH requires explicitly authorized local users.";
      }
      {
        assertion = !builtins.elem cfg.port config.services.openssh.ports;
        message = "The ML-DSA SSH listener and the existing OpenSSH listener must use distinct ports.";
      }
    ];

    systemd.services.${serviceName} = {
      description = "SSH with ML-DSA-87 authentication";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        Type = "exec";
        StateDirectory = serviceName;
        StateDirectoryMode = "0700";
        RuntimeDirectory = serviceName;
        RuntimeDirectoryMode = "0755";
        UMask = "0077";
        ExecStartPre = [
          "${prepareKeys}"
          "${ssh}/sbin/sshd -t -f ${serverConfig}"
        ];
        ExecStart = "${ssh}/sbin/sshd -D -e -f ${serverConfig}";
        KillMode = "process";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };
}
