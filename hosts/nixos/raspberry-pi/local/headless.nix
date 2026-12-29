{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.boot.loader.raspberry-pi) firmwarePath;
in
{
  # This host has no console or operator. PID 1 arms the BCM2835 watchdog and
  # renews its deadline; the kernel feeds the hardware timer, whose limit is
  # about 16 s. A kernel hang or panic therefore resets the board within 16 s,
  # and a stalled PID 1 after RuntimeWatchdogSec. Mainline truncates a timeout
  # to the timer's 20-bit tick range where the vendor tree clamps it, so keep
  # each value at 15 s or below, or with a remainder of 10 to 15 s modulo 16.
  systemd.settings.Manager = {
    # PID 1 renews the deadline at least every half interval, so a unit reload
    # that blocks it has 30 s on slow storage. This bounds how long PID 1 may
    # stall, not how long boot or activation may take.
    RuntimeWatchdogSec = "60s";
    # The final shutdown phase pings only between unmount passes.
    RebootWatchdogSec = "5min";
  };

  # Root and the primary account have locked passwords, so the emergency shell
  # cannot be entered and would hold the boot at its prompt. Continue to SSH
  # when a mount such as the firmware partition fails. Enable it again only
  # together with a console and a root password.
  systemd.enableEmergencyMode = false;

  # A boot that continued without the firmware partition would let the boot
  # loader installer write the firmware into the root filesystem and report
  # success. Remove this together with the setting above.
  system.preSwitchChecks.firmwarePartitionMounted = ''
    case "''${2-}" in
    switch | boot)
      if ! ${lib.getExe' pkgs.util-linux "mountpoint"} --quiet ${lib.escapeShellArg firmwarePath}; then
        echo "${firmwarePath} is not mounted; the boot loader is not installed." >&2
        exit 1
      fi
      ;;
    esac
  '';
}
