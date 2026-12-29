{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  userHome = config.users.users.${config.system.primaryUser}.home;
  policy = myLib.ssh.postQuantum;
  target = (import ../../../../shared/local/ssh-targets.nix).raspberryPi;
  sshConfig = policy.clientConfig {
    inherit pkgs target;
    name = "pi-backup";
    identityFile = "${userHome}/.ssh/id_mldsa87_pi_backup";
  };
in
{
  # Pull mutable Homebridge and Scrypted state once a week. The Pi only
  # streams tar; compression and encryption happen off-device. Keep the
  # historical unit and state directory names so existing archives remain.
  systemd.services.raspberry-pi-homebridge-backup = {
    description = "Encrypted off-device Raspberry Pi application backup";
    after = [ "homelab-lan-ready.service" ];
    requires = [ "homelab-lan-ready.service" ];
    path = with pkgs; [
      coreutils
      zstd
    ];
    serviceConfig = {
      Type = "oneshot";
      User = config.system.primaryUser;
      StateDirectory = "raspberry-pi-homebridge-backups";
      StateDirectoryMode = "0700";
      UMask = "0077";
      TimeoutStartSec = "30min";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      PrivateTmp = true;
    };
    script = checkedShellText {
      name = "raspberry-pi-homebridge-backup";
      text =
        myLib.templates.renderText
          {
            name = "raspberry-pi-homebridge-backup-script.sh";
            text = ''
              # shellcheck shell=bash
              set -euo pipefail
              stamp="$(date -u +%Y%m%dT%H%M%SZ)"
              backup="$STATE_DIRECTORY/$stamp.backup"
              stage="$(mktemp -d -- "$STATE_DIRECTORY/.backup.XXXXXXXX")"
              cleanup() {
                if [[ -d "$stage" ]]; then
                  rm -f -- "$stage/archive.cms" "$stage/archive.sig"
                  rmdir -- "$stage"
                fi
              }
              trap cleanup EXIT

              openssl() {
                env -u OPENSSL_CONF_INCLUDE -u OPENSSL_MODULES OPENSSL_CONF=/dev/null \
                  @openssl@ "$@"
              }

              @ssh@ -F @sshConfig@ -T root@@targetAddress@ backup |
                zstd -q -1 -c |
                openssl cms -encrypt -binary -stream -outform DER -aes-256-gcm -keyid \
                  -recip @desktopRecipient@ -recip @macbookRecipient@ \
                  -recip_kdf HKDF-SHA256 -aes256-wrap -out "$stage/archive.cms"

              openssl pkeyutl -sign -rawin -inkey @signingKey@ \
                -in "$stage/archive.cms" -out "$stage/archive.sig"
              openssl pkeyutl -verify -rawin -pubin -inkey @signingPublicKey@ \
                -in "$stage/archive.cms" -sigfile "$stage/archive.sig" >/dev/null

              mv -T --update=none-fail -- "$stage" "$backup"
            '';
          }
          {
            ssh = lib.getExe (policy.package pkgs);
            inherit sshConfig;
            targetAddress = target.address;
            openssl = lib.getExe' (lib.getBin pkgs.openssl_4_1) "openssl";
            desktopRecipient = ./homebridge-backup-desktop.pem;
            macbookRecipient = ./homebridge-backup-macbook.pem;
            signingKey = lib.escapeShellArg "${userHome}/.local/state/nix-conf/pi-backup-signing-v1/identity.pem";
            signingPublicKey = ./homebridge-backup-signer.pem;
          };
    };
  };

  systemd.timers.raspberry-pi-homebridge-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Sun *-*-* 03:30:00";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
  };
}
