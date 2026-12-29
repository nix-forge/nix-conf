{
  config,
  pkgs,
  osConfig ? null,
  ...
}:
let
  cursor = config.stylix.cursor;
  hyprlockPackage = if osConfig != null then osConfig.programs.hyprlock.package else pkgs.hyprlock;
  monitor = "desc:ASUSTek COMPUTER INC PG32UCWM";
  mouse = import ../../shared/local/mouse.nix;
in
{
  # Match the monitor by its EDID make/model prefix so the rule survives using
  # a different DisplayPort socket. The 31.5-inch panel is about 140 PPI, so
  # the shared scaling module resolves its physical dimensions to 1.5x. That
  # produces a 2560x1440 logical desktop while driving every native pixel.
  # The alternate 1080p/480 Hz mode remains an explicit gaming choice because
  # it needs a different scale and should not replace the sharp desktop mode.
  wayland.windowManager.hyprland = {
    displayScaling = {
      enable = true;
      displays.${monitor} = {
        mode = "3840x2160@240";
        position = "0x0";
        resolution = {
          width = 3840;
          height = 2160;
        };
        # ASUS specifies a 696.58 x 391.82 mm visible area. The option takes
        # whole millimetres; rounding each dimension preserves the 140 PPI
        # result and therefore the intended conventional 1.5 scale.
        physicalSizeMm = {
          width = 697;
          height = 392;
        };
      };

      # A 16px logical cursor resolves to 24 physical pixels at 1.5x. The
      # generic module exports that size to native Wayland apps, XWayland,
      # GTK, Qt, Chromium, Stylix, and the UWSM session.
      cursor = {
        enable = true;
        logicalSize = 16;
        referenceOutput = monitor;
      };
    };

    # Hyprland's Lua API applies the ordinary compositor settings through one
    # `hl.config` table.  Keeping the table under this Nix option makes Home
    # Manager generate that API call correctly.
    settings.config = {
      # Steam still uses XWayland. Keep its buffers at native pixels so the
      # compositor does not resample text at the output's fractional scale.
      # Steam supplies its matching UI scale through the NixOS package wrapper.
      xwayland.force_zero_scaling = true;

      general = {
        resize_on_border = true;
      };

      input = {
        follow_mouse = 2;
        float_switch_override_focus = 0;
        natural_scroll = false;
        accel_profile = "flat";
        sensitivity = mouse.speed - 1;
        touchpad.natural_scroll = true;
      };
      misc = {
        # Allow applications to raise their windows after a notification action.
        focus_on_activate = true;
        # Show a plain background until the wallpaper renderer has a frame.
        disable_hyprland_logo = true;
        disable_splash_rendering = true;
        background_color = "rgb(000000)";
        vrr = 0;
        key_press_enables_dpms = true;
        mouse_move_enables_dpms = true;
      };
      binds = {
        workspace_back_and_forth = true;
        allow_workspace_cycles = true;
      };
      dwindle = {
        force_split = 2;
        preserve_split = true;
      };
      master.mfact = 0.6;
      scrolling.column_width = 0.85;
      ecosystem = {
        no_update_news = true;
        no_donation_nag = true;
      };
    };

    settings.window_rule = [
      {
        match = {
          class = "^(org\\.pulseaudio\\.pavucontrol|com\\.saivert\\.pwvucontrol)$";
          modal = false;
        };
        float = true;
        center = true;
        size = [
          680
          540
        ];
      }
      {
        match = {
          class = "^org\\.gnome\\.Resources$";
          modal = false;
        };
        float = true;
        center = true;
        size = [
          960
          640
        ];
      }
      {
        match = {
          class = "(?i)^wootility$";
          modal = false;
        };
        float = true;
        center = true;
        size = [
          1120
          700
        ];
      }
      {
        match.class = "(?i)^polkit-gnome-authentication-agent-1$";
        float = true;
        center = true;
      }
      {
        match = {
          class = "^zoom$";
          modal = true;
        };
        float = true;
        center = true;
      }
      {
        match = {
          class = "^(firefox|zen|zen-beta|zen-twilight)$";
          # Match during the first configure so Gecko supplies the video size.
          title = "^Picture-in-Picture$";
        };
        float = true;
        pin = true;
        keep_aspect_ratio = true;
        no_initial_focus = true;
        move = [
          "monitor_w - window_w - 16"
          "monitor_h - window_h - 16"
        ];
      }
    ];

    extraConfig = ''
      do
        local gecko = { firefox = true, zen = true, ["zen-beta"] = true, ["zen-twilight"] = true }
        local bitwarden = "Extension: (Bitwarden Password Manager)"

        local function place_bitwarden_popup(window)
          if not window.mapped or window.pinned or not gecko[window.class] then
            return
          end
          if window.title ~= bitwarden and window.title:find(bitwarden .. " - ", 1, true) ~= 1 then
            return
          end

          hl.dispatch(hl.dsp.window.float({ action = "set", window = window }))
          hl.dispatch(hl.dsp.window.resize({ x = 480, y = 630, window = window }))
          hl.dispatch(hl.dsp.window.center({ window = window }))
          hl.dispatch(hl.dsp.window.pin({ action = "set", window = window }))
        end

        -- Zen can publish the extension title after the window is mapped.
        hl.on("window.open", place_bitwarden_popup)
        hl.on("window.title", place_bitwarden_popup)
      end
    '';
  };

  desktop.hdr = {
    enable = true;
    output = monitor;
    mode = "3840x2160@240";
    position = "0x0";
    scale = 1.5;
    # Match the ASUS Display P3 OSD preset at gamma 2.2 and 6500 K.
    colorManagement = "dp3";
    sdrEotf = "gamma22";
    autoHdr = 1;
    # Disable adaptive sync because it causes flickering in some games.
    vrr = 0;
  };

  # Use the NVIDIA decoder directly when it supports the source, with mpv's
  # normal automatic hardware and software fallback for other formats.
  programs.mpv.config.hwdec = "nvdec,auto-safe";

  # Display resampling depends on reliable presentation timestamps. Keep the
  # audio clock as the default and make cadence testing available without
  # interpolation through `mpv --profile=display-cadence`.
  programs.mpv.profiles.display-cadence = {
    profile-desc = "Match video cadence to the display without interpolation";
    video-sync = "display-resample";
    interpolation = false;
  };

  # Moonfin's Linux renderer uses an embedded texture. The Jellyfin shim
  # gives media a native mpv surface that can signal HDR to Hyprland.
  home.packages = [ pkgs.jellyfin-mpv-shim ];
  xdg.configFile."jellyfin-mpv-shim/mpv.conf".text = ''
    vo=gpu-next
    profile=high-quality
    hwdec=${config.programs.mpv.config.hwdec}
    target-colorspace-hint-mode=${config.programs.mpv.config.target-colorspace-hint-mode}
  '';

  # Keep the authentication surface declarative so Home Manager renders the
  # native Hyprlock configuration and can validate its Nix structure.
  programs.hyprlock = {
    enable = true;
    package = hyprlockPackage;
    settings = {
      general = {
        hide_cursor = false;
        ignore_empty_input = true;
        immediate_render = true;
      };

      auth.fingerprint.enabled = false;
    };
  };

  # The module supplies toolkit hints and cursor sizes. This desktop adds its
  # theme and NVIDIA device selection.
  wayland.windowManager.hyprland.uwsm = {
    environment = {
      GBM_BACKEND = "nvidia-drm";
      HYPRCURSOR_THEME = cursor.name;
      XCURSOR_THEME = cursor.name;
    };
    # The RTX 4070 drives the physical gaming monitor, so keep the compositor on
    # that GPU. Multi-GPU ordering is a hardware policy, not a reusable default.
    # The host udev policy gives the PCI device a stable alias without colons:
    # Aquamarine reserves colons as the separator in AQ_DRM_DEVICES.
    compositorEnvironment.AQ_DRM_DEVICES = "/dev/dri/desktop-nvidia-card";
  };
}
