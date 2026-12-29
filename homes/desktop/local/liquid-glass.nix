# Liquid Glass materials, in macOS points and measured on macOS 27 in dark mode.
#
# The shell, and the applications styled in application-glass.nix, paint every glass
# shape in black at `mask`. HyprGlass removes that key and makes the material behind
# it, so tone, blur, rim and shadow are set here only.
{
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  fixes = import ../../../overlays/temporary { inherit inputs pkgs; };

  # The shell draws 14 logical pixels where macOS draws 13 points.
  px = points: points * 14.0 / 13.0;

  mask = 0.30;

  # tone: luma over a backdrop b in 0-255 is slope * b + lift, then bends at `knee`
  # toward `ceiling`, which keeps light text readable over any backdrop. macOS has no
  # such limit: over white its own menu text falls below 3:1.
  # rim and glow: light added to the edge, as a share of white, so they take the
  # backdrop's hue. outline: black, just outside the edge.
  regular = {
    slope = 0.64;
    lift = 36;
    knee = 86;
    ceiling = 108;
    saturation = 1.7;
    near = 6.5;
    far = 21;
    farMix = 0.5;
    lensBand = 12;
    lensShift = 9;
    rim = 1;
    rimInner = 0.65;
    rimTop = 0.25;
    rimBottom = 0.25;
    rimSide = 0.10;
    glow = 0.035;
    glowDepth = 5;
    outline = 0.5;
    outlineEnds = 0.85;
    outlineSides = 0.85;
    shadowOffset = 0;
    shadowBlur = 0;
    shadowAlpha = 0.0;
  };

  clear = regular // {
    slope = 0.61;
    lift = 31;
    knee = 95;
    ceiling = 118;
    saturation = 1.8;
    near = 4;
    far = 0;
    farMix = 0.0;
    lensShift = 45;
    rimTop = 0.40;
    rimBottom = 0.40;
    rimSide = 0.0;
    glow = 0.07;
    glowDepth = 5.5;
    outlineEnds = 0.0;
    outlineSides = 0.65;
  };

  dock = clear // {
    slope = 0.74;
    lift = 17;
    knee = 125;
    ceiling = 165;
    saturation = 1.55;
    near = 2.5;
    lensShift = 20;
    rimTop = 0.22;
    rimBottom = 0.22;
    rimSide = 0.02;
    glow = 0.045;
    glowDepth = 5;
    outlineSides = 0.0;
  };

  # Behind the body of a window: tone and diffusion only, the edge is the window's own.
  pane = lib.mapAttrs (_: _: 0) regular // {
    knee = 255;
    ceiling = 255;
    saturation = 1;
    near = 30;
  };

  floating = {
    shadowOffset = 8;
    shadowBlur = 30;
    shadowAlpha = 0.26;
  };

  materials = {
    panel = regular // floating;
    toolbar = regular // floating;
    menu = regular // {
      shadowOffset = 4;
      shadowBlur = 16;
      shadowAlpha = 0.26;
    };
    banner = regular // {
      rimTop = 0.17;
      rimBottom = 0.17;
      rimSide = 0.0;
      outlineEnds = 0.0;
      outlineSides = 0.0;
    };
    # The card under a Live Activity is darker than a popover and keeps more of the hue.
    activity =
      regular
      // floating
      // {
        slope = 0.30;
        lift = 23;
        knee = 80;
        ceiling = 96;
        saturation = 2.0;
      };
    search = regular // {
      inherit (clear) slope lift;
      knee = 92;
      ceiling = 118;
      saturation = 1.5;
      near = 7;
      far = 18;
      farMix = 0.7;
      rimTop = 0.16;
      rimBottom = 0.17;
      rimSide = 0.02;
      outlineEnds = 0.0;
      outlineSides = 0.0;
      shadowOffset = 20;
      shadowBlur = 40;
      shadowAlpha = 0.38;
    };
    tile = clear;
    # Icons behind the volume capsule stay sharp, and its lens is wider.
    hud = clear // {
      near = 1;
      lensBand = 20;
      lensShift = 42;
    };
    inherit dock;
    # The strip carries an application name, so it stops short of the Dock's ceiling.
    switcher = dock // {
      knee = 90;
      ceiling = 130;
    };
    # A sidebar takes little light but much of the hue. Out of focus a window is flat.
    sidebar = pane // {
      slope = 0.16;
      lift = 27;
      knee = 58;
      ceiling = 72;
      saturation = 4;
    };
    sidebar-inactive = pane // {
      lift = 37;
    };
    # Darker than Terminal's, so that the colours of the theme stay readable.
    terminal = pane // {
      slope = 0.11;
      lift = 5;
      knee = 17;
      ceiling = 24;
      saturation = 3;
    };
    terminal-inactive = pane // {
      lift = 9;
    };
  };

  # Layer namespaces and the material each is made of.
  layers = {
    noctalia-panel = "panel";
    noctalia-attached-panel = "panel";
    noctalia-quick-detail = "panel";
    noctalia-activity = "activity";
    noctalia-notification = "banner";
    noctalia-notification-center = "banner";
    noctalia-launcher = "search";
    noctalia-quick-controls = "tile";
    noctalia-osd = "hud";
    noctalia-dock = "dock";
    noctalia-window-switcher = "switcher";
    noctalia-capture-toolbar = "toolbar";
    # The Super+Tab switcher, keyed by its style sheet.
    hyprshell_switch = "switcher";
  };

  popups = {
    material = "menu";
    inherit mask;
  };

  # Window classes, as regular expressions. The first match counts.
  windows = [
    # Browser engines draw their own menus, with a soft black shadow that would read as
    # the key. Their glass is inside the page, see application-glass.nix.
    {
      class = lib.concatStringsSep "|" [
        "[Cc]ode"
        "[Cc]ursor"
        "[Ss]ignal"
        "[Vv]esktop"
        "[Ss]potify"
        "[Ww]ootility"
        "[Bb]itwarden"
        "feishin"
        "t3code"
        "com\\.t3tools\\..*"
        "chatgpt.*"
        "chrom(e|ium).*"
        "google-chrome.*"
        "helium.*"
        "web-terminal-browser"
        "zoom.*"
      ];
    }
    {
      class = "com\\.mitchellh\\.ghostty";
      material = "terminal";
      inactive = "terminal-inactive";
      inherit mask popups;
    }
    {
      class = lib.concatStringsSep "|" [
        "org\\.gnome\\.(Nautilus|TextEditor|Calendar|Papers|Resources)"
        "dev\\.noctalia\\.Noctalia"
        "firefox.*"
        "zen(-.*)?"
      ];
      material = "sidebar";
      inactive = "sidebar-inactive";
      inherit mask popups;
    }
    # The GTK and Qt themes key the menus of every other application.
    {
      class = ".*";
      inherit popups;
    }
  ];

  render = m: {
    inherit (m)
      slope
      lift
      knee
      ceiling
      saturation
      glow
      ;
    near_px = px m.near;
    far_px = px m.far;
    far_mix = m.farMix;
    lens_band_px = px m.lensBand;
    lens_shift_px = px m.lensShift;
    rim_px = px m.rim;
    rim_inner = m.rimInner;
    rim_top = m.rimTop;
    rim_bottom = m.rimBottom;
    rim_side = m.rimSide;
    glow_px = px m.glowDepth;
    outline_px = px m.outline;
    outline_ends = m.outlineEnds;
    outline_sides = m.outlineSides;
    shadow_y_px = px m.shadowOffset;
    shadow_blur_px = px m.shadowBlur;
    shadow_alpha = m.shadowAlpha;
  };

  shadowRoom = m: {
    offset = px m.shadowOffset;
    blur = px m.shadowBlur;
  };
in
{
  # HyprGlass hooks the compositor's renderer ABI. Without a plugin for this Hyprland
  # the desktop uses native blur, and applications paint opaque menus and sidebars.
  lib.liquidGlass.enable = fixes.supports "hyprglass" osConfig.programs.hyprland.package;
  lib.liquidGlass.mask = mask;

  # For config/hyprglass.lua.
  lib.liquidGlass.compositor = {
    inherit mask layers windows;
    popups = "menu";
    materials = lib.mapAttrs (_: render) materials;
  };

  # For the lock and login screens, which draw their own glass: HyprGlass covers neither.
  lib.liquidGlass.login = lib.mapAttrs (_: render) {
    # The field is a tint in the wallpaper with hardly an edge.
    field = regular // {
      rimTop = 0.12;
      rimBottom = 0.12;
      outlineEnds = 0.25;
      outlineSides = 0.25;
    };
    inherit (materials) menu panel;
  };

  # For Noctalia's shell.material: the key, and room for the compositor's shadows.
  lib.liquidGlass.shell = {
    compositor = true;
    inherit mask;
    panel_shadow = shadowRoom materials.panel;
    menu_shadow = shadowRoom materials.menu;
    search_shadow = shadowRoom materials.search;
    toolbar_shadow = shadowRoom materials.toolbar;
  };
}
