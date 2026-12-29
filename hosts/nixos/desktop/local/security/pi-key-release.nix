{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  policy = myLib.ssh.postQuantum;
  ssh = lib.getExe' (policy.package pkgs) "ssh";
  target = (import ../../../../shared/local/ssh-targets.nix).raspberryPi;
  sourceAddress = config.site.network.desktopTrustedAddress;
  sshName = "nix-seal-pi-ssh";
  unlockName = "nix-seal-pi-unlock";
  sshConfig = policy.clientConfig {
    inherit pkgs target;
    name = "nix-seal-pi-recovery";
    identityFile = "none";
  };
  sshCommand = "${ssh} -F ${sshConfig} -T -b ${sourceAddress}";
  release = pkgs.writeShellApplication {
    name = "nix-seal-pi-key-release";
    text = ''
      if ${sshCommand} -i "$CREDENTIALS_DIRECTORY/${sshName}" -- nix-seal-pi status </dev/null; then
        exit 0
      else
        case $? in
          3) ;;
          4) exit 0 ;; # The automatic LUKS slot has yet to be enrolled.
          *) exit 1 ;;
        esac
      fi

      # The unit discards standard output; a performed unlock is recorded on
      # standard error.
      exec ${sshCommand} -i "$CREDENTIALS_DIRECTORY/${sshName}" -- nix-seal-pi unlock \
        < "$CREDENTIALS_DIRECTORY/${unlockName}" >&2
    '';
  };
in
{
  nixSeal.secrets = {
    ${sshName} = { };
    ${unlockName} = { };
  };

  systemd.services.nix-seal-pi-key-release = {
    description = "Recover the Pi nix-seal key volume over authenticated SSH";
    requires = [ "nix-seal.service" ];
    after = [
      "network-online.target"
      "nix-seal.service"
    ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      # The Pi admits recovery only from the reserved wired address. Skip
      # this timer run while that address has no route to the Pi.
      ExecCondition = "${lib.getExe' pkgs.iproute2 "ip"} -4 route get ${target.address} from ${sourceAddress}";
      ExecStart = lib.getExe release;
      LoadCredential = map (name: "${name}:${config.nixSeal.secrets.${name}.path}") [
        sshName
        unlockName
      ];
      DynamicUser = true;
      NoNewPrivileges = true;
      PrivateDevices = true;
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_NETLINK"
        "AF_UNIX"
      ];
      IPAddressDeny = "any";
      IPAddressAllow = "${target.address}/32";
      UMask = "0077";
      LimitCORE = 0;
      TimeoutStartSec = "90s";
      # The timer repeats this check, so a routine one is silent. Failures and
      # a performed unlock arrive on stderr at warning priority and pass the
      # filter. StandardError is explicit because it otherwise follows
      # StandardOutput.
      StandardOutput = "null";
      StandardError = "journal";
      SyslogLevel = "warning";
      LogLevelMax = "warning";
    };
  };
  systemd.timers.nix-seal-pi-key-release = {
    description = "Check whether the Pi nix-seal key volume needs recovery";
    wantedBy = [ "timers.target" ];
    # Only the desktop may start a recovery: the Pi holds no credential and
    # needs no route into this network, so it cannot announce a reboot. A
    # notification from the Pi would allow this poll to be removed.
    timerConfig = {
      OnBootSec = "30s";
      OnUnitInactiveSec = "5min";
      AccuracySec = "5s";
    };
  };
}
