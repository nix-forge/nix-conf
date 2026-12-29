{
  config,
  inputs,
  lib,
  pkgs,
  self,
  system,
  ...
}:
let
  fixes = import ../../../overlays/temporary { inherit inputs pkgs; };
in
{
  # Keep the workstation's interactive shell explicit. The generic modules
  # remain reusable in lightweight, recovery, and non-Hyprland profiles.
  desktop.enable = true;
  desktop.noctalia.enable = true;
  gtk.gtk3.extraConfig.gtk-overlay-scrolling = true;
  gtk.gtk4.extraConfig.gtk-overlay-scrolling = true;
  # UWSM can retain DISPLAY while the Xwayland listener is unavailable.
  home.file."${config.home.homeDirectory}/.Xresources".onChange = lib.mkForce ''
    if [[ -n ''${DISPLAY:-} ]] && ${lib.getExe pkgs.xrdb} -query >/dev/null 2>&1; then
      ${lib.getExe pkgs.xrdb} -merge ${lib.escapeShellArg "${config.home.homeDirectory}/.Xresources"}
    fi
  '';
  stylix.targets.gtk.extraCss =
    let
      inherit (config.wayland.windowManager.hyprland.settings.config.decoration) rounding;
    in
    ''
      /* Match the compositor on client-decorated windows with exposed corners. */
      window.csd:not(.maximized):not(.fullscreen):not(.tiled):not(.tiled-top):not(.tiled-right):not(.tiled-bottom):not(.tiled-left) {
        border-radius: ${toString rounding}px;
      }
    ''
    + builtins.readFile ./config/scrollbars.css;
  # "Prevent sleep while running" should preserve tasks without leaving the
  # unlocked desktop or OLED display awake through Chromium's native inhibitor.
  desktop.idle.backgroundAppClasses = [ "chatgpt" ];
  # Night light stays in the compositor. The physical ASUS display exposes
  # brightness through DDC/CI, so Noctalia can use the ddcutil package and the
  # active-seat I2C access supplied by the NixOS hardware profile.
  desktop.noctalia = {
    dock = {
      enable = true;
      # Follow homes/macbook-pro-m4/local/dock.nix in the same order, using
      # installed Linux counterparts for Finder, Messages, Calendar, Preview
      # and Activity Monitor. Apple-only services do not get dead shortcuts.
      pinned = [
        "org.gnome.Nautilus"
        "com.mitchellh.ghostty"
        "code"
        "t3code"
        "zen-beta"
        "signal"
        "vesktop"
        "spotify"
        "org.gnome.Calendar"
        "org.gnome.Papers"
        "noctalia-settings"
        "org.gnome.Resources"
      ];
    };
    darkAppIcons = {
      enable = true;
      nativeArtwork = {
        firefox = "${config.programs.firefox.package}/share/icons/hicolor/128x128/apps/firefox.png";
        google-chrome = "${pkgs.google-chrome}/share/icons/hicolor/256x256/apps/google-chrome.png";
        noctalia = "${pkgs.noctalia.src}/assets/noctalia.svg";
        "org.moonfin.linux" = "${pkgs.moonfin}/share/icons/hicolor/512x512/apps/org.moonfin.linux.png";
        "ai.storyteller.gridcraft" =
          "${pkgs.gridcraft}/share/icons/hicolor/scalable/apps/ai.storyteller.gridcraft.svg";
        "ai.storyteller.lightcraft" =
          "${pkgs.lightcraft}/share/icons/hicolor/scalable/apps/ai.storyteller.lightcraft.svg";
      };
    };
    nightLight = {
      enable = true;
      dayTemperature = 6500;
      # Noctalia's blue gamma table reaches zero at 1900 K.
      nightTemperature = 1900;
      # The one-hour fade finishes at 20:00, three hours before a 23:00
      # bedtime. The existing morning fade finishes at 07:00.
      sunset = "19:30";
      sunrise = "06:30";
    };
    brightness = {
      enable = true;
      enableDdcutil = true;
    };
  };
  # The keyboard on the ASUS display's hub is shared with a MacBook that sleeps.
  desktop.monitorKvm.enable = true;
  desktop.bar.networkCommand = "iwgtk";
  desktop.applications.networkBackend = "iwd";
  desktop.applications.sessionLauncher = "uwsm app --";
  desktop.applications.fileManagerPackage =
    lib.mkIf (fixes.supports "nautilus-compact-sidebar" pkgs.nautilus)
      (self.packages.${system}.nautilus-compact-sidebar.override { inherit (pkgs) nautilus; });
  dconf.settings = {
    "org/gnome/nautilus/icon-view".default-zoom-level = "small-plus";
    "org/gnome/nautilus/list-view".default-zoom-level = "small";
  };
  # Ghostty's desktop service starts it on demand and opens a fresh window on
  # subsequent invocations. UWSM exports the graphical session to D-Bus.
  desktop.workflow.terminalCommand = "${lib.getExe config.programs.ghostty.package} +new-window --working-directory=${lib.escapeShellArg config.home.homeDirectory}";

  # Older revisions linked these generated files directly into the Nix store.
  # Home Manager treats those links as foreign and otherwise blocks the first
  # switch that moves them under Home Manager ownership.
  xdg.configFile."hypr/hyprland.lua".force = true;
  xdg.configFile."noctalia/config.toml".force = true;
  xdg.configFile."systemd/user/noctalia.service".force = true;

  # ChatGPT splits its processes between Chromium and UWSM scopes. Bound the
  # Chromium group because the measured scope retained nearly 8 GiB resident
  # and reached roughly 21 GiB including swap during a prior workload. Keep a
  # pressure threshold below the hard ceiling, bound swap separately, and
  # preserve surviving processes after a child OOM. Chromium uses the first
  # prefix too, so this is intentionally a browser-family policy.
  xdg.configFile."systemd/user/app-org.chromium.Chromium-.scope.d/50-oom-policy.conf".text = ''
    [Scope]
    MemoryHigh=10G
    MemoryMax=12G
    OOMPolicy=continue
  '';
  # Allow cold agent/tool memory to spill to swap. A 4 GiB
  # swap ceiling pinned anonymous pages while the host still had swap space.
  # Keep this allowance in its own file so a scoped repair can install it
  # without replacing the running Home Manager generation's other limits.
  xdg.configFile."systemd/user/app-org.chromium.Chromium-.scope.d/70-swap-headroom.conf".text = ''
    [Scope]
    MemorySwapMax=8G
  '';
  xdg.configFile."systemd/user/app-Hyprland-chatgpt-.scope.d/50-oom-policy.conf".text = ''
    [Scope]
    OOMPolicy=continue
  '';

  # Keep the ICC MIME handler's upstream metadata and use its Nix executable.
  xdg.dataFile."applications/gcm-import.desktop".source =
    let
      colorManager = pkgs.gnome-color-manager;
    in
    pkgs.runCommand "gcm-import.desktop" { } ''
      substitute "${colorManager}/share/applications/gcm-import.desktop" "$out" \
        --replace-quiet 'Exec=/usr/bin/gcm-import ' 'Exec=${lib.getExe' colorManager "gcm-import"} '
    '';

  xdg.dataFile."applications/noctalia-settings.desktop".source =
    let
      entry = pkgs.makeDesktopItem {
        name = "noctalia-settings";
        desktopName = "System Settings";
        exec = "${lib.getExe config.programs.noctalia.package} msg settings-open";
        icon = "preferences-system";
        categories = [ "Settings" ];
        startupWMClass = "dev.noctalia.Noctalia";
      };
    in
    "${entry}/share/applications/noctalia-settings.desktop";

  # Noctalia already shows the active network and opens iwgtk on demand. Hide
  # iwgtk's separate status-notifier autostart without removing the app.
  xdg.configFile."autostart/iwgtk-indicator.desktop".text = ''
    [Desktop Entry]
    Hidden=true
  '';

  # Rotate nature and cityscapes on the 4K display. Astronomy downloads are opt-in.
  desktop.wallpaper = {
    enable = true;
    motion.enable = true;
    initialFetches = 1;
    categories.space.enable = false;
    connections = {
      esaHubble.enable = true;
      esaWebb.enable = true;
      wikimediaCommons = {
        enable = true;
        licenses = [
          "CC0"
          "Public domain"
          "Public Domain"
          "CC BY 3.0"
          "CC BY 4.0"
          "CC BY-SA 3.0"
          "CC BY-SA 4.0"
        ];

      };
    };
  };
}
