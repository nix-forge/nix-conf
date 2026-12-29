{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  self,
  system,
  ...
}:
let
  fixes = import ../../../overlays/temporary { inherit inputs pkgs; };
  # The shell patches are written against this release and must be ported with it.
  patchedNoctaliaVersion = fixes.supportedVersion "noctalia-compact-controls";
  hyprland = osConfig.programs.hyprland.package;
  inherit (config.lib) liquidGlass;
  useHyprGlass = liquidGlass.enable;
  glassNamespaces = lib.attrNames liquidGlass.compositor.layers;
  decorationLayout = "close,minimize,maximize:";
  hyprglass = self.packages.${system}.hyprglass.override {
    inherit hyprland;
    inherit (pkgs) hyprlandPlugins;
  };
in
{
  assertions = [
    {
      assertion = pkgs.noctalia.version == patchedNoctaliaVersion;
      message = ''
        noctalia-compact-controls patches Noctalia ${patchedNoctaliaVersion}, but nixpkgs provides
        ${pkgs.noctalia.version}. Port the patches, then update
        overlays/temporary/noctalia-compact-controls.nix.
      '';
    }
  ];

  wayland.windowManager.hyprland = {
    plugins = lib.optional useHyprGlass "${hyprglass}/lib/libhyprglass.so";
    extraConfig = lib.optionalString useHyprGlass ''
      local liquidGlass = ${lib.generators.toLua { } liquidGlass.compositor}
      ${builtins.readFile ./config/hyprglass.lua}
    '';
    settings = {
      # Start tiled window borders at the transparent bar's reserved edge.
      config.general.gaps_out = lib.mkIf useHyprGlass {
        top = 0;
        right = 10;
        bottom = 10;
        left = 10;
      };
      config.decoration = {
        # Hyprshell asks for a dimmed screen behind its switcher; glass needs none.
        dim_around = lib.mkIf useHyprGlass 0;
        shadow.enabled = false;
        blur = {
          enabled = true;
          size = 8;
          passes = 2;
          noise = 0.0;
        };
      };
      layer_rule = [
        {
          name = "noctalia-glass";
          match.namespace = "^(${lib.concatStringsSep "|" glassNamespaces})$";
          blur = !useHyprGlass;
          blur_popups = !useHyprGlass;
          ignore_alpha = 0.3;
          # The shell already animates its surfaces.
          no_anim = true;
        }
        {
          name = "noctalia-menu-bar";
          match.namespace = "^noctalia-bar-.+$";
          blur = !useHyprGlass;
          no_anim = true;
        }
        {
          name = "noctalia-screenshot-thumbnail";
          match.namespace = "^noctalia-screenshot-thumbnail$";
          no_anim = true;
        }
      ];
      window_rule = [
        {
          name = "noctalia-settings";
          match.class = "^dev\\.noctalia\\.Noctalia$";
          float = true;
          center = true;
        }
      ];
    };
  };

  stylix.targets.hyprshell.glassMask = lib.mkIf useHyprGlass liquidGlass.compositor.mask;

  # GTK can read this from the settings portal or directly from settings.ini.
  dconf.settings."org/gnome/desktop/wm/preferences".button-layout = decorationLayout;
  gtk.gtk3.extraConfig.gtk-decoration-layout = decorationLayout;
  gtk.gtk4.extraConfig.gtk-decoration-layout = decorationLayout;

  programs.noctalia.package = lib.mkForce (
    self.packages.${system}.noctalia-compact-controls.override { inherit (pkgs) noctalia; }
  );

  programs.noctalia.settings = {
    shell.material = lib.mkIf useHyprGlass liquidGlass.shell;
    # Only popups of ordinary windows draw these; the compositor shades the glass ones.
    shell.popup_shadows = lib.mkIf useHyprGlass (lib.mkForce true);

    # The menu bar shows music only, never videos. The shell knows the public music sites.
    shell.mpris.music_sites = [ "navidrome.${config.site.network.homelabDomain}" ];

    # Items of the patched shell, ahead of the shared power and session ones.
    shell.session.actions = lib.mkBefore [
      { action = "about"; }
      { action = "settings"; }
    ];

    shell.launcher = {
      layout = "simple";
      categories = false;
      show_app_origin_indicator = false;
      fit_results = true;
      width = 600;
      compact = lib.mkForce true;
    };

    control_center = lib.mkIf useHyprGlass {
      compact_home = true;
      sidebar = lib.mkForce "none";
      width = lib.mkForce 600;
      show_session_button = lib.mkForce false;
      media.show_visualizer = false;
      shortcuts = lib.mkForce [
        { type = "wifi"; }
        { type = "bluetooth"; }
        { type = "notification"; }
        { type = "nightlight"; }
      ];
    };
    shell.panel = {
      control_center_position = "top_right";
      floating_offset = 14;
      open_near_click_control_center = false;
      borders = !useHyprGlass;
    };

    dock = lib.mkIf useHyprGlass {
      border_width = 0.0;
      main_axis_padding = lib.mkForce 10;
      cross_axis_padding = lib.mkForce 10;
      item_spacing = lib.mkForce 3;
    };
    notification = lib.mkIf useHyprGlass {
      # Let the material draw the edge. Noctalia retains the critical-alert border.
      border_width = 0.0;
      show_progress_bar = false;
      # The first banner and the Notification Center column start at the same place.
      offset_y = lib.mkForce 15;
    };
    osd = lib.mkIf useHyprGlass {
      border = lib.mkForce false;
      follow_focused_output = true;
      # In line with the banners below it.
      offset_x = lib.mkForce 16;
    };

    bar.default = {
      background_opacity = lib.mkIf useHyprGlass 0.0;
      compositor_blur = !useHyprGlass;
      color = lib.mkIf useHyprGlass "#ffffff";
      start = lib.mkForce [
        "session"
        "active_window"
      ];
      center = lib.mkForce [ "workspaces" ];
      # Live Activities come first, as in macOS: they show only while music plays or an app
      # uses the microphone, a camera or the screen.
      end = lib.mkForce [
        "activity_media"
        "activity_privacy"
        "tray"
        "notifications"
        "bluetooth"
        "network"
        "launcher"
        "control-center"
        "clock"
      ];
    };

    widget = {
      # Page dots: one per occupied workspace, the focused one solid.
      workspaces = {
        style = "regular";
        show_labels = false;
        label_source = "name";
        hide_when_empty = true;
        pill_scale = 0.45;
        active_pill_size = 1.0;
        inactive_pill_size = 1.0;
        focused_color = "on_surface";
        occupied_color = "#ffffff66";
        empty_color = "#ffffff66";
        change_color_on_hover = false;
      };
      # The bold application name beside the system menu.
      active_window = {
        display = "text_only";
        show_app_name = true;
        font_weight = 700;
        show_empty_label = true;
        empty_label = "Desktop";
        min_length = 0;
        max_length = 260;
      };
      notifications.hide_when_no_unread = true;
      network.actions.left = "panel-toggle control-center network";
      bluetooth.actions.left = "panel-toggle control-center bluetooth";
      tray = {
        icon_color = lib.mkIf useHyprGlass (lib.mkForce "#ffffff");
        icon_type = "symbolic";
        monochrome_icons = true;
        # Their own icons change with recording, a hot device or unread messages.
        icon_override_blacklist = [
          "obs"
          "coolercontrol"
          "signal"
          "vesktop"
        ];
      };
      session = {
        glyph = "nixos";
        scale = 1.15;
      };
      control-center = {
        glyph = "switches";
        actions.left = "panel-toggle control-center";
      };
      clock.actions = {
        left = "panel-toggle control-center notifications";
        right = "panel-toggle control-center calendar";
      };
    };
  };
}
