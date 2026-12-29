{ config, lib, ... }:
let
  # This interactive host must not advertise fourteen concurrent derivations
  # each with an unbounded compiler pool. Native job receipts separately state
  # that daemon builders are outside the macOS process-group watchdog.
  settings = {
    max-jobs = 1;
    cores = 8;
    eval-cores = 4;
    # A hung builder otherwise keeps its output lock, and every client waiting
    # on it, indefinitely. Both limits are in seconds and apply per build.
    max-silent-time = 3600;
    timeout = 8 * 60 * 60;
  };
in
lib.mkMerge [
  (lib.mkIf config.determinateNix.enable { determinateNix.customSettings = settings; })
  (lib.mkIf (!config.determinateNix.enable) { nix.settings = settings; })
]
