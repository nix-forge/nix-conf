{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.keyboard.macosShortcuts;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  bitwarden = import ../browsers/shared/.bitwarden-shortcuts.nix { inherit lib pkgs; };
  remapShortcut = lib.replaceStrings [ "+" ] [ "-" ];
  # Firmware supplies Alt at Option and Super at Command. Never swap them here.
  #
  # Command is the application key: every ordinary application receives Command
  # chords as the Control chords it already understands. Only exceptions are
  # listed, so a newly installed application needs no entry. xremap uses the
  # first rule that binds a chord, which puts exceptions before the default.
  rule = name: application: remap: {
    inherit name application remap;
    exact_match = true;
  };
  only = name: applications: rule name { only = applications; };
  except = name: applications: rule name { not = applications; };

  letters = lib.stringToCharacters "abcdefghijklmnopqrstuvwxyz";
  digits = map toString (lib.range 0 9);
  punctuation = [
    "Comma"
    "Dot"
    "Slash"
    "Semicolon"
    "Apostrophe"
    "Backslash"
    "Equal"
    "Minus"
    "Enter"
  ];
  commandToControl =
    modifiers: keys:
    lib.genAttrs' keys (key: lib.nameValuePair "Super-${modifiers}${key}" "Ctrl-${modifiers}${key}");

  # Command+H and Command+M hide and minimise on macOS. Hyprland does neither,
  # and Control+H and Control+M are unrelated commands, so both stay unbound.
  # Hyprland owns Command+Shift with W and with the screenshot digits.
  # Command+Shift+Q logs out on macOS and must not quit an application here.
  commands =
    commandToControl "" (lib.subtractLists [ "h" "m" "q" ] letters ++ digits ++ punctuation)
    // commandToControl "Shift-" (lib.subtractLists [ "q" "w" ] letters ++ punctuation);
  textNavigation = {
    Super-Left = "Home";
    Super-Right = "End";
    Super-Up = "Ctrl-Home";
    Super-Down = "Ctrl-End";
    Super-Shift-Left = "Shift-Home";
    Super-Shift-Right = "Shift-End";
    Super-Shift-Up = "Ctrl-Shift-Home";
    Super-Shift-Down = "Ctrl-Shift-End";
    # GTK and Gecko keep the newline when the caret starts the line.
    Super-BackSpace = "Ctrl-Shift-BackSpace";
    Alt-Left = "Ctrl-Left";
    Alt-Right = "Ctrl-Right";
    Alt-BackSpace = "Ctrl-BackSpace";
    Alt-Delete = "Ctrl-Delete";
  }
  # Hyprland needs the original chord for directional window moves.
  // lib.optionalAttrs (!windowActions) {
    Alt-Shift-Left = "Ctrl-Shift-Left";
    Alt-Shift-Right = "Ctrl-Shift-Right";
  };
  history = {
    Super-LeftBrace = "Alt-Left";
    Super-RightBrace = "Alt-Right";
    Super-Shift-LeftBrace = "Ctrl-PageUp";
    Super-Shift-RightBrace = "Ctrl-PageDown";
  };
  defaults = commands // textNavigation // history;

  # Hyprland's bindings in desktop.workflow answer these chords. It closes windows
  # politely, so applications still offer to save. Without that module, keep the
  # Control chord.
  windowActions = config.desktop.workflow.enable or false;
  closeWindow.Super-w = if windowActions then "Super-Shift-w" else "Ctrl-w";
  quitByClosingWindows.Super-q = if windowActions then "Ctrl-Alt-Super-q" else "Ctrl-q";

  geckoBrowsers = [ "firefox" ] ++ zenBrowsers;
  zenBrowsers = [
    "zen"
    "zen-beta"
    "zen-twilight"
  ];
  apps = cfg.applications;
  untouched = apps.native ++ apps.guests;
  rules.keymap = [
    # Stock Chrome reserves Ctrl+Shift+L for vertical tabs. The browser's
    # configured extension chord is translated only inside Chrome.
    (only "Bitwarden autofill in Chrome" [ "google-chrome" ] {
      Super-Shift-l = remapShortcut bitwarden.chromeLinux;
    })
    (only "Bitwarden autofill in Firefox, Zen and Helium" (geckoBrowsers ++ [ "helium" ]) {
      Super-Shift-l = remapShortcut bitwarden.geckoAndHeliumLinux;
    })
    (only "Browser commands"
      (
        geckoBrowsers
        ++ [
          "google-chrome"
          "chromium"
          "helium"
        ]
      )
      {
        # Bitwarden's native Linux popup command uses U.
        Super-Shift-y = "Ctrl-Shift-u";
        # macOS browsers open history with Y, because Command+H hides them.
        Super-y = "Ctrl-h";
        Super-Alt-Left = "Ctrl-PageUp";
        Super-Alt-Right = "Ctrl-PageDown";
        Super-Alt-i = "Ctrl-Shift-i";
      }
    )
    (only "Nautilus commands" [ "org.gnome.Nautilus" ] {
      Super-BackSpace = "Delete";
      Super-Up = "Alt-Up";
      Super-Down = "Enter";
      Super-Shift-Dot = "Ctrl-h";
      Super-Shift-g = "Ctrl-l";
    })
    (only "Spotify playback" [ "spotify" ] {
      Super-Left = "Ctrl-Left";
      Super-Right = "Ctrl-Right";
      Super-Up = "Ctrl-Up";
      Super-Down = "Ctrl-Down";
    })
    # Control+C interrupts and Control+D ends the shell in an embedded terminal.
    # Chromium's Insert chords copy and paste in its terminal and text fields.
    (only "Applications with an embedded terminal" apps.embeddedTerminal (
      removeAttrs defaults [ "Super-d" ]
      // {
        Super-c = "Ctrl-Insert";
        Super-v = "Shift-Insert";
        Super-x = "Shift-Delete";
      }
    ))
    (only "Close window" apps.withoutCloseCommand closeWindow)
    # Closing windows would leave these running, or lose the browser session.
    (only "Quit by command" apps.quitCommand { Super-q = "Ctrl-q"; })
    # Chrome and Chromium expose Exit through the app menu.
    (only "Quit through the Chromium menu" [ "google-chrome" "chromium" ] {
      Super-q = [
        "Alt-f"
        "x"
      ];
    })
    # Helium binds Command+Q itself.
    (except "Quit by closing windows" (untouched ++ [ "helium" ]) quitByClosingWindows)
    # Zen binds these two Command chords itself.
    (only "Zen defaults" zenBrowsers (
      removeAttrs defaults [
        "Super-Shift-c"
        "Super-Shift-m"
      ]
    ))
    (except "Defaults" (untouched ++ apps.terminals ++ apps.embeddedTerminal ++ zenBrowsers) defaults)
  ];
  rulesFile = (pkgs.formats.yaml { }).generate "macos-shortcuts.yaml" rules;
in
{
  options.keyboard.macosShortcuts = {
    enable = lib.mkEnableOption "macOS-style shortcut roles with separate Command and Control";
    deviceNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Names, substrings or device paths of keyboards to remap on Linux. Firmware must already provide Mac modifier placement.";
    };
    ignoredDeviceNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Device names or paths excluded from Linux keyboard remapping.";
    };
    applications =
      lib.mapAttrs
        (
          _: description:
          lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            inherit description;
          }
        )
        {
          native = "Window classes that bind Command themselves and receive every chord unchanged. As in the other lists, a class without a dot also matches the last part of a dotted class, and `/…/` is a regular expression.";
          guests = "Window classes of games, virtual machines and remote desktops, which receive every chord unchanged.";
          terminals = "Window classes of terminals without Command bindings. Only closing and quitting are translated, because Control chords reach the shell.";
          embeddedTerminal = "Window classes of Chromium-based applications that contain a terminal and do not bind Command.";
          withoutCloseCommand = "Window classes without a close command of their own, where Command+W closes the window.";
          quitCommand = "Window classes that must quit with Control+Q, because closing their windows leaves them running or loses state.";
        };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      # Native application modules consume the same feature flag on both OSes.
      assertions = lib.optionals isLinux [
        {
          assertion = config.wayland.windowManager.hyprland.enable;
          message = "keyboard.macosShortcuts requires Hyprland on Linux for application-aware remapping.";
        }
        {
          assertion = cfg.deviceNames != [ ];
          message = "keyboard.macosShortcuts requires an explicit keyboard match on Linux.";
        }
      ];
    })
    (lib.mkIf (cfg.enable && isLinux) {
      keyboard.macosShortcuts.applications = {
        native = [
          "code"
          "Code"
          "com.mitchellh.ghostty"
          "com.t3tools.T3Code"
          "t3code"
          "mpv"
        ];
        guests = [
          # Without a focused window there is no application to translate for.
          "/^$/"
          "/^steam_app_/"
          "/\\.exe$/"
          "/^Minecraft/"
          "gamescope"
          "org.gnome.Connections"
          "remote-viewer"
          "virt-viewer"
          "virt-manager"
          ".virt-manager-wrapped"
        ];
        terminals = [
          "org.gnome.Console"
          "XTerm"
        ];
        embeddedTerminal = [
          "chatgpt"
          "cursor"
          "Cursor"
        ];
        withoutCloseCommand = config.keyboard.macosShortcuts.applications.terminals ++ [
          "ai.storyteller.lightcraft"
          "blueman-manager"
          "com.obsproject.Studio"
          "com.saivert.pwvucontrol"
          "dconf-editor"
          "dev.noctalia.Noctalia"
          "feishin"
          "handy"
          "nvidia-settings"
          "org.coolercontrol.CoolerControl"
          "org.gnome.baobab"
          "org.gnome.Characters"
          "org.gnome.Maps"
          "org.gnome.Music"
          "org.gnome.seahorse.Application"
          "org.gnome.SimpleScan"
          "org.moonfin.linux"
          "org.prismlauncher.PrismLauncher"
          "org.rncbc.qpwgraph"
          "qt5ct"
          "qt6ct"
          "Signal"
          "signal"
          "spotify"
          "wootility"
        ];
        quitCommand = geckoBrowsers ++ [
          "bitwarden"
          "discord"
          "Signal"
          "signal"
          "Vesktop"
          "vesktop"
          "wootility"
        ];
      };
      home.packages = [ pkgs.xremap.hyprland ];
      xdg.configFile."xremap/macos-shortcuts.yaml".source = rulesFile;
      systemd.user.services.macos-shortcuts = {
        Unit = {
          Description = "Mac-style GUI shortcuts on the work keyboard";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = lib.escapeShellArgs (
            [
              (lib.getExe pkgs.xremap.hyprland)
              "--desktop"
              "hypr"
              "--watch=device"
              "--no-window-logging"
              "--allow-launch=false"
            ]
            ++ lib.concatMap (name: [
              "--ignore"
              name
            ]) cfg.ignoredDeviceNames
            ++ lib.concatMap (name: [
              "--device"
              name
            ]) cfg.deviceNames
            ++ [ rulesFile ]
          );
          Restart = "on-failure";
          RestartSec = 2;
          NoNewPrivileges = true;
          RestrictAddressFamilies = [
            "AF_UNIX"
            "AF_NETLINK"
          ];
          UMask = "0077";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    })
    (lib.mkIf (cfg.enable && isDarwin) {
      # Option+Shift+arrows move windows. Use the Linux word-selection chord
      # in AppKit text controls and keep Command+Shift for line selection.
      home.file."Library/KeyBindings/DefaultKeyBinding.dict".text =
        lib.generators.toPlist { escape = true; }
          {
            "^${"$"}${builtins.fromJSON ''"\uF702"''}" = "moveWordLeftAndModifySelection:";
            "^${"$"}${builtins.fromJSON ''"\uF703"''}" = "moveWordRightAndModifySelection:";
          };
    })
  ];
}
