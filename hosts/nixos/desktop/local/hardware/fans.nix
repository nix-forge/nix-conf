{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  cmp = lib.getExe' pkgs.diffutils "cmp";
  install = lib.getExe' pkgs.coreutils "install";
in
{
  # nct6683 only monitors this MSI board; its PWM attributes are read-only.
  # The dedicated driver exposes controls and restores BIOS mode on unload.
  # Keep a single driver owning the Super-I/O registers.
  boot.blacklistedKernelModules = [ "nct6683" ];
  boot.extraModulePackages = [ config.boot.kernelPackages.nct6687d ];
  boot.kernelModules = [ "nct6687" ];

  programs.coolercontrol.enable = true;

  # CoolerControl rewrites its own configuration, so keep that in persistent
  # service state rather than an immutable /etc file. Install a file only when
  # its source here changes: rewiring then reaches a machine that already has
  # state, and edits made in the application survive ordinary restarts. The
  # replaced file stays beside it as *.previous.
  systemd.services.coolercontrold = {
    after = [ "systemd-modules-load.service" ];
    environment.CC_CONFIG_DIR = "/var/lib/coolercontrol";
    serviceConfig = {
      StateDirectory = "coolercontrol";
      StateDirectoryMode = "0700";
      UMask = "0077";
    };
    preStart = checkedShellText {
      name = "seed-coolercontrol-config";
      text = ''
        seed() {
          local source=$1 target=/var/lib/coolercontrol/$2
          if ${cmp} -s -- "$source" "$target.seed"; then
            return
          fi
          if [ -e "$target" ]; then
            ${install} -m 0600 -- "$target" "$target.previous"
          fi
          ${install} -m 0600 -- "$source" "$target"
          # Record the source last, so an interrupted start installs it again.
          ${install} -m 0600 -- "$source" "$target.seed"
        }
        seed ${./fans.toml} config.toml
        seed ${./fan-names.toml} overrides.toml
      '';
    };
  };
}
