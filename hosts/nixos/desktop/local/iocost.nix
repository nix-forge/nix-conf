{ config, ... }: {
  hardware.ioCost = {
    enable = true;
    kernelDevicePatterns = [ "nvme[0-9]*n[0-9]*" ];
    unitName = "desktop-iocost";
  };
  systemd.slices = {
    # This workstation gives foreground user work priority under contention.
    user.sliceConfig.IOWeight = 200;
    # Homelab services a person is waiting on rank between the session and
    # system.slice at its default 100. The homelab module creates this root
    # slice and leaves its weight to the host.
    # The module itself ranks homelab.slice below system.slice.
    homelab_interactive.sliceConfig.IOWeight = 150;
  };
  system.build.desktopIOCostPolicy = config.system.build.ioCostPolicy;
}
