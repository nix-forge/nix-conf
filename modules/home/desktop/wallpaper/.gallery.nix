# The Commons gallery: its command, the Fuzzel picker built on it, and the
# periodic catalog refresh.
{
  config,
  lib,
  myLib,
  pkgs,
  catalog,
  control,
  wallpaperPolicy,
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  inherit (pkgs.workstation-runtime) wallpaperTools;
  cfg = config.desktop.wallpaper;
  galleryService = "desktop-wallpaper-gallery.service";

  wallpaperGallery = writeShellApplication {
    name = "desktop-wallpaper-gallery";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.imagemagick
    ]
    ++ lib.optional cfg.motion.enable pkgs.ffmpeg;
    inheritPath = false;
    text = ''
      exec ${lib.getExe' wallpaperTools "wallpaper-gallery"} ${
        pkgs.writeText "wallpaper-gallery-policy.json" (
          builtins.toJSON {
            state = "${config.xdg.stateHome}/desktop-wallpaper";
            policyCommand = lib.getExe wallpaperPolicy;
            inherit control;
            inherit (cfg.rotation) width height;
            inherit (cfg.connections.wikimediaCommons) userAgent licenses;
            motion = cfg.motion.enable;
            collections = catalog.galleryCollections;
          }
        )
      } "$@"
    '';
  };

  wallpaperPicker = writeShellApplication {
    name = "desktop-wallpaper-picker";
    runtimeInputs = [
      pkgs.fuzzel
      pkgs.libnotify
      pkgs.systemd
    ];
    inheritPath = false;
    text = ''
      gallery=${lib.getExe wallpaperGallery}
      if ! rows=$("$gallery" menu 2>&1); then
        notify-send --urgency=critical 'Wallpaper' "$rows"
        exit 1
      fi
      scenes=(refresh)
      titles=('Refresh Commons collection')
      icons=("")
      while IFS=$'\t' read -r scene title icon; do
        scenes+=("$scene")
        titles+=("$title")
        icons+=("$icon")
      done <<< "$rows"
      if ! selected=$(
        for index in "''${!scenes[@]}"; do
          if [[ -n "''${icons[index]}" ]]; then
            printf '%s\0icon\x1f%s\n' "''${titles[index]}" "''${icons[index]}"
          else
            printf '%s\n' "''${titles[index]}"
          fi
        done | fuzzel --dmenu --index --width 64 --prompt 'Wallpaper: '
      ); then
        exit 0
      fi
      if [[ "$selected" =~ ^[0-9]+$ ]] && (( selected < ''${#scenes[@]} )); then
        scene=''${scenes[selected]}
        if [[ "$scene" == refresh ]]; then
          notify-send 'Wallpaper' 'Refreshing the Commons collections.' || true
          if ! result=$(systemctl --user start ${galleryService} 2>&1); then
            notify-send --urgency=critical 'Wallpaper' "$result"
            exit 1
          fi
          exec "$0"
        fi
        if ! "$gallery" cached "$scene"; then
          notify-send 'Wallpaper' 'Preparing the selected Commons original for offline playback.' || true
        fi
        if ! result=$("$gallery" apply "$scene" 2>&1); then
          notify-send --urgency=critical 'Wallpaper' "$result"
          exit 1
        fi
      fi
    '';
  };
in
{
  inherit wallpaperPicker;

  config = {
    home.packages = [
      wallpaperPicker
      wallpaperGallery
    ];
    xdg.desktopEntries.desktop-wallpaper = {
      name = "Wallpaper";
      exec = lib.getExe wallpaperPicker;
      icon = "preferences-desktop-wallpaper";
      categories = [
        "Settings"
        "DesktopSettings"
      ];
    };

    systemd.user.services.desktop-wallpaper-gallery = {
      Unit = {
        Description = "Refresh the Commons wallpaper catalog";
        After = [
          "network-online.target"
          "desktop-wallpaper-directories.service"
        ];
        Requires = [ "desktop-wallpaper-directories.service" ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${lib.getExe wallpaperGallery} refresh";
        TimeoutStartSec = "10min";
        UMask = "0077";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        ReadWritePaths = [ "${config.xdg.stateHome}/desktop-wallpaper" ];
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
      };
    };

    systemd.user.timers.desktop-wallpaper-gallery = {
      Unit.Description = "Keep the Commons wallpaper catalog current";
      Timer = {
        OnStartupSec = "90s";
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "5min";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
