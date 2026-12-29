{ lib, ... }: {
  programs.gamemode = {
    enable = lib.mkDefault true;
    enableRenice = lib.mkDefault true;

    settings = {
      general = {
        # XanMod uses the upstream scheduler, which does not provide SCHED_ISO.
        # Explicitly keep this off instead of requesting an unavailable policy.
        softrealtime = lib.mkDefault "off";

        # Give games a modest, temporary CPU and I/O scheduling preference
        # without risking priority inversion in GPU driver or compositor work.
        renice = lib.mkDefault 10;
        ioprio = lib.mkDefault 0;
        inhibit_screensaver = lib.mkDefault 1;
      };
    };
  };
}
