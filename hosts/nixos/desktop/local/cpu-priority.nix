_: {
  # Weights only apply under contention, so idle CPU stays available to all.
  # Root slices default to 100 each, which ranked daemon builds and homelab
  # work equal to the whole interactive session. A unit's own weight, such as
  # nix-daemon's, only orders it against siblings inside system.slice.
  systemd.slices = {
    user.sliceConfig.CPUWeight = 400;
    # Homelab services a person is waiting on. The homelab module creates this
    # root slice and leaves its weight to the host; the underscore keeps it out
    # of homelab.slice, whose members share that slice's weight. At the default
    # 100 the tier would rank equal to builds and scans in system.slice.
    # The module itself ranks homelab.slice below system.slice.
    homelab_interactive.sliceConfig.CPUWeight = 200;
  };
}
