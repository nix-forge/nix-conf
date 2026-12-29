# Every `desktop.wallpaper` option except the per-source connection settings,
# which each source declares beside its fetcher.
{
  config,
  lib,
  catalog,
  connectionOptions,
}:
let
  picturesDirectory =
    if config.xdg.userDirs.pictures != null then
      config.xdg.userDirs.pictures
    else
      "${config.home.homeDirectory}/Pictures";

  sourceOverrides = lib.mapAttrs (
    _: _:
    lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Override this connection in this category; null inherits its parent. A globally disabled connection remains unavailable.";
    }
  ) catalog.connections;
  categoryOptions =
    leaves:
    {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Include this category in downloads and rotation. Disabling a parent also disables all its subcategories.";
      };
      connections = sourceOverrides;
    }
    // lib.optionalAttrs (leaves != { }) {
      subcategories = lib.mapAttrs (_: _: categoryOptions { }) leaves;
    };
in
{
  enable = lib.mkEnableOption "a local, Wayland-native wallpaper experience";

  loginPicture = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "/var/lib/login-wallpaper/current.jpg";
    description = ''
      JPEG file that also receives the current rotating wallpaper, for a login
      screen that cannot read this home. Its directory must exist, belong to this
      user, and pass the login screen's group on to new files (setgid).
    '';
  };

  mode = lib.mkOption {
    type = lib.types.enum [
      "static"
      "rotate"
      "video"
    ];
    default = "rotate";
    description = ''
      static uses Hyprpaper, rotate uses awww with a timed local collection,
      and video uses mpvpaper. Only one renderer is started at a time.
    '';
  };

  outputs = lib.mkOption {
    type = lib.types.attrsOf lib.types.path;
    default = { };
    example = lib.literalExpression ''
      { DP-1 = ./wallpaper.png; }
    '';
    description = "Static-mode image paths keyed by Hyprland output name.";
  };

  directory = lib.mkOption {
    type = lib.types.str;
    default = "${picturesDirectory}/Wallpapers";
    defaultText = "The configured XDG Pictures directory, falling back to ~/Pictures, plus /Wallpapers.";
    example = "/mnt/media/wallpapers";
    description = ''
      Local rotating-wallpaper collection. Populate it with 4K SDR PNG,
      JPEG, WebP, AVIF, or GIF files. Enabled sources may add reviewed
      derivatives in the background.
    '';
  };

  fitMode = lib.mkOption {
    type = lib.types.enum [
      "contain"
      "cover"
      "tile"
      "fill"
    ];
    default = "cover";
    description = "How Hyprpaper scales static images.";
  };

  rotation = {
    width = lib.mkOption {
      type = lib.types.ints.positive;
      default = 3840;
      description = "Minimum wallpaper width and downloaded derivative width. Rotation accepts only images within one percent of the configured width-to-height ratio.";
    };

    height = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2160;
      description = "Minimum wallpaper height and downloaded derivative height.";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "30min";
      example = "1h";
      description = "Systemd duration between wallpaper changes.";
    };

    outputs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "DP-1"
        "HDMI-A-1"
      ];
      description = "Outputs changed together; an empty list changes every output.";
    };

    transition = lib.mkOption {
      type = lib.types.enum [
        "none"
        "simple"
        "fade"
        "left"
        "right"
        "top"
        "bottom"
        "wipe"
        "wave"
        "grow"
        "center"
        "any"
        "outer"
        "random"
      ];
      default = "fade";
      description = "The awww transition used only at change time.";
    };

    transitionDuration = lib.mkOption {
      type = lib.types.numbers.between 0.1 10.0;
      default = 0.8;
      description = "Duration, in seconds, of the non-static awww transition.";
    };

    transitionFps = lib.mkOption {
      type = lib.types.ints.between 1 120;
      default = 30;
      description = "Frame rate cap for the brief wallpaper transition.";
    };
  };

  video = {
    path = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/alice/Videos/ambient-4k.webm";
      description = "Local video file for video mode. Remote URLs are intentionally unsupported.";
    };

    output = lib.mkOption {
      type = lib.types.str;
      default = "ALL";
      description = "mpvpaper output selector, such as ALL or DP-1.";
    };

    pauseWhenHidden = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Ask mpvpaper to pause when a fullscreen window hides the background.";
    };
  };

  motion.enable = lib.mkEnableOption ''
    downloaded landscape and cityscape footage with unlock animation or continuous motion
  '';

  categories = lib.mapAttrs (_: category: categoryOptions category.subcategories) catalog.categories;
  personal = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Include manually imported images without a source connection, subject to the display geometry checks.";
  };
  connections = connectionOptions;

  initialFetches = lib.mkOption {
    type = lib.types.ints.between 0 8;
    default = 2;
    description = ''
      Number of serial fetch attempts per enabled source when the graphical
      session starts. This seeds a usable local rotation library without an
      unbounded bulk download. Set to 0 to disable session seeding.
    '';
  };
}
