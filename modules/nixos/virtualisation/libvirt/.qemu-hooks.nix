# libvirt QEMU hooks: the boot-profile guard and per-guest sleep inhibitors.
{
  config,
  lib,
  myLib,
  pkgs,
  mkControl,
  guestManifest,
  vfioDeviceManifest,
  profileMarker,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) getExe';
  writeShellScript = myLib.writers.writeShellScript { inherit pkgs; };

  profileGuard = mkControl "libvirt-workstation-profile-guard" null "profile-guard" {
    inherit guestManifest;
    inherit profileMarker;
    inherit vfioDeviceManifest;
    vfioProfile = cfg.vfio.specialisationName;
  };

  sleepInhibitorHook = mkControl "libvirt-workstation-sleep-inhibitor-hook" null "sleep-hook" {
    inherit guestManifest;
    systemctl = getExe' pkgs.systemd "systemctl";
    systemdEscape = getExe' pkgs.systemd "systemd-escape";
  };

  sleepInhibitorReady = writeShellScript "libvirt-workstation-sleep-inhibitor-ready" (
    myLib.templates.renderText
      {
        name = "libvirt-workstation-sleep-inhibitor-ready.sh";
        text = ''
          # shellcheck shell=bash
          set -euo pipefail
          # systemd-inhibit invokes this only after logind grants the inhibitor.
          @getExe_pkgs_systemd_systemd_notify@ --ready
          exec @getExe_pkgs_coreutils_sleep@ infinity
        '';
      }
      {
        getExe_pkgs_systemd_systemd_notify = getExe' pkgs.systemd "systemd-notify";
        getExe_pkgs_coreutils_sleep = getExe' pkgs.coreutils "sleep";
      }
  );

  sleepInhibitor = writeShellScript "libvirt-workstation-sleep-inhibitor" (
    myLib.templates.renderText
      {
        name = "libvirt-workstation-sleep-inhibitor.sh";
        text = ''
          # shellcheck shell=bash
          set -euo pipefail
          # systemd-inhibit clears notification state in its child. Preserve only
          # this service's socket so readiness still follows acquisition of the lock.
          exec @getExe_pkgs_systemd_systemd_inhibit@ \
            --what=sleep --who="libvirt-guest-$1" \
            --why=managed-guest-is-running --mode=block \
            @getExe_pkgs_coreutils_env@ "NOTIFY_SOCKET=''${NOTIFY_SOCKET:?}" \
            @sleepInhibitorReady@
        '';
      }
      {
        getExe_pkgs_systemd_systemd_inhibit = getExe' pkgs.systemd "systemd-inhibit";
        getExe_pkgs_coreutils_env = getExe' pkgs.coreutils "env";
        inherit sleepInhibitorReady;
      }
  );
in
{
  virtualisation.libvirtd.hooks.qemu = {
    "10-workstation-profile-guard" = profileGuard;
    "20-workstation-sleep-inhibitor" = sleepInhibitorHook;
  };

  systemd.services."libvirt-workstation-sleep-inhibit@" = {
    description = "Prevent host sleep while managed libvirt guest %i is running";
    serviceConfig = {
      Type = "notify";
      NotifyAccess = "all";
      TimeoutStartSec = 15;
      ExecStart = "${sleepInhibitor} %I";
      Restart = "always";
      RestartSec = 5;
      CapabilityBoundingSet = "";
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectControlGroups = true;
      ProtectHome = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [ "AF_UNIX" ];
      RestrictRealtime = true;
      SystemCallArchitectures = "native";
      UMask = "0077";
    };
  };
}
