{ config, lib, ... }:
let
  inherit (config.services.journald.settings) Journal;
  # NixOS renders list values as repeated settings. The last value takes effect.
  storage = lib.last ([ "auto" ] ++ lib.toList (Journal.Storage or [ ]));
in
lib.mkIf (storage == "auto" || storage == "persistent") {
  systemd.services.systemd-journal-flush = {
    # NixOS restarts journald when its settings change. The stock flush unit
    # stays active after boot, so it needs to follow the daemon's lifecycle.
    # Its existing ordering and mount requirements still govern the flush.
    partOf = [ "systemd-journald.service" ];
    wantedBy = [ "systemd-journald.service" ];
  };
}
