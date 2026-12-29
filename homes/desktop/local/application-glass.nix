# Liquid Glass in applications: menus, popovers and sidebars, as on macOS 27. Toolbars
# get capsules; content, sheets and tooltips stay opaque.
#
# GTK, Qt, Gecko and Ghostty paint the key of liquid-glass.nix and the compositor makes
# the material. A browser engine cannot do that for a menu inside its page, so those
# applications blur their own page with the closest fill.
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
  inherit (config.lib) liquidGlass;
  fixes = import ../../../overlays/temporary { inherit inputs pkgs; };
  personal = self.packages.${system};
  glass = ./config/glass;
  keyed = lib.mkIf liquidGlass.enable;

  geckoChrome =
    file:
    keyed (
      lib.mkAfter ''
        :root {
          --glass-key: rgb(0 0 0 / ${toString liquidGlass.mask});
        }
        ${builtins.readFile (glass + "/gecko.css")}
        ${builtins.readFile file}
      ''
    );

  # GTK's own style sheet reaches every window, so it cannot make one application's
  # window transparent, and these have no class to match. libadwaita also loads a
  # style-dark.css from an application's resources, and an overlay can add one. It
  # calls the file deprecated in the log; the sidebars turn opaque if it stops.
  resourceOverlay =
    name: styles: extra:
    pkgs.linkFarm "${name}-overlay" (
      {
        "style-dark.css" = pkgs.concatText "style-dark.css" (
          [ (glass + "/sidebar-overlay.css") ] ++ styles
        );
      }
      // extra
    );

  # calendar.css is written for the layout of the patched release.
  calendarSupported = fixes.supports "gnome-calendar-toolbar" pkgs.gnome-calendar;
  calendar =
    if calendarSupported then
      personal.gnome-calendar-toolbar.override { inherit (pkgs) gnome-calendar; }
    else
      pkgs.gnome-calendar;
  calendarOverlay =
    resourceOverlay "gnome-calendar" (lib.optional calendarSupported ./config/calendar.css)
      { };
  sidebarApplications =
    pkgs.runCommandLocal "sidebar-glass-applications"
      { nativeBuildInputs = [ pkgs.makeBinaryWrapper ]; }
      ''
        makeWrapper ${lib.getExe calendar} "$out/bin/gnome-calendar" \
          --set G_RESOURCE_OVERLAYS /org/gnome/calendar=${calendarOverlay}
        makeWrapper ${lib.getExe pkgs.papers} "$out/bin/papers" \
          --set G_RESOURCE_OVERLAYS /org/gnome/papers=${resourceOverlay "papers" [ ] { }}
      '';

  resources =
    if fixes.supports "resources-compact-sidebar" pkgs.resources then
      personal.resources-compact-sidebar.override { inherit (pkgs) resources; }
    else
      pkgs.resources;
  resourcesOverlay = resourceOverlay "resources" [ ./config/resources.css ] {
    "icons/scalable/actions" = "${personal.noctalia-application-symbols.resources}/icons";
  };
  # Hyprland can keep telling a window that it is suspended after its workspace
  # comes back, and the graphs then stand still. -s ignores that state, for about
  # 0.2% of one core while the window is hidden.
  systemMonitor = pkgs.symlinkJoin {
    name = "resources-desktop";
    paths = [ resources ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/resources" \
        --add-flags -s \
        --set G_RESOURCE_OVERLAYS /org/gnome/Resources=${resourcesOverlay}
    '';
  };
in
{
  stylix.targets.gtk.extraCss = lib.mkMerge [
    # Before its first use. Without HyprGlass the same surfaces are opaque.
    (lib.mkBefore ''
      @define-color glass_key ${
        if liquidGlass.enable then "rgba(0, 0, 0, ${toString liquidGlass.mask})" else "@popover_bg_color"
      };
      @define-color glass_edge ${if liquidGlass.enable then "transparent" else "alpha(white, 0.14)"};
    '')
    (builtins.readFile (glass + "/gtk3.css"))
  ];
  # Stylix gives GTK 3 and GTK 4 one file, but GTK 3 rejects variables and nesting.
  xdg.configFile."gtk-4.0/gtk.css".source = lib.mkForce (
    pkgs.concatText "gtk.css" [
      config.xdg.configFile."gtk-3.0/gtk.css".source
      ./config/nautilus.css
      ./config/papers.css
      (glass + "/gtk4.css")
    ]
  );

  home.packages = [
    sidebarApplications
    systemMonitor
  ];
  # D-Bus starts Calendar by this file, not through PATH.
  xdg.dataFile."dbus-1/services/org.gnome.Calendar.service".text = ''
    [D-BUS Service]
    Name=org.gnome.Calendar
    Exec=${sidebarApplications}/bin/gnome-calendar --gapplication-service
  '';

  programs = {
    ghostty.settings = {
      background-opacity = keyed (lib.mkForce liquidGlass.mask);
      # Its own title bar, like every other window here; Hyprland draws none.
      window-decoration = "client";
      gtk-toolbar-style = "flat";
      gtk-custom-css = "${./config/ghostty.css}";
    };

    firefox.profiles.default.userChrome = geckoChrome (glass + "/firefox.css");
    zen-browser.profiles.default = {
      userChrome = geckoChrome (glass + "/zen.css");
      settings = keyed {
        "zen.widget.linux.transparency" = true;
        # The compositor flattens an unfocused window; Zen's own grey is opaque.
        "zen.view.grey-out-inactive-windows" = false;
      };
    };

    spicetify.enabledSnippets = [ (builtins.readFile (glass + "/spotify.css")) ];

    vesktop.vencord = {
      themes.glass = glass + "/vesktop.css";
      settings.enabledThemes = lib.mkAfter [ "glass.css" ];
    };

    vscode.remote.clientSettings = {
      "workbench.experimental.modernUI" = true;
      "workbench.modernUIFrostedGlass" = true;
      "workbench.modernUIFrostedGlassOpacity" = 83;
      "workbench.reduceTransparency" = "off";
      "workbench.colorCustomizations" = {
        "menu.background" = "#2b2b2d";
        "quickInput.background" = "#2b2b2d";
        "notifications.background" = "#2b2b2d";
        "editorHoverWidget.background" = "#2b2b2d";
        "menu.border" = "#ffffff2e";
        "widget.border" = "#ffffff2e";
        "editorHoverWidget.border" = "#ffffff2e";
        "notificationCenter.border" = "#ffffff2e";
        "notifications.border" = "#ffffff24";
        "menu.separatorBackground" = "#ffffff24";
        "pickerGroup.border" = "#ffffff24";
        "notificationCenterHeader.background" = "#ffffff0d";
        "editorHoverWidget.statusBarBackground" = "#ffffff0d";
        "menu.selectionBackground" = "#ffffff26";
        "quickInputList.focusBackground" = "#ffffff26";
        "list.hoverBackground" = "#ffffff33";
        "keybindingLabel.background" = "#ffffff1a";
        "keybindingLabel.border" = "#ffffff1a";
        "keybindingLabel.bottomBorder" = "#ffffff33";
      };
    };
  };

  # Read once "Custom CSS" is on in Feishin's settings, which it keeps itself.
  # Feishin sets its own font on the root element, hence the priority.
  xdg.configFile."feishin/custom.css".text = ''
    :root {
      --theme-content-font-family: ${config.stylix.fonts.sansSerif.name}, sans-serif !important;
    }
  ''
  + builtins.readFile (glass + "/feishin.css");
}
