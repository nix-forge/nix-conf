{ config, lib, ... }:
let
  base = fromTOML (builtins.readFile ./rift/config.toml);
  sharedWorkspaces = builtins.fromJSON (
    builtins.readFile ../../shared/local/keyboard/workspaces.json
  );
  riftLayouts = {
    master = "master_stack";
    scrolling = "scrolling";
  };

  # Capability declarations already own the bundle IDs for these packages.
  # An optional feature contributes no rule when its application is disabled.
  capabilityIds =
    names:
    lib.concatMap (
      name:
      let
        app = config.macos.applicationCapabilities.apps.${name} or { enable = false; };
      in
      lib.optional app.enable app.bundleId
    ) names;

  zenId = "app.zen-browser.zen";
  ghosttyId = "com.mitchellh.ghostty";

  namedWorkspacePolicy = {
    # B is a manual comparison workspace for secondary browsers and reference windows.
    B = {
      symbol = "binoculars";
    };
    C = {
      symbol = "globe";
      apps = [ zenId ];
    };
    D = {
      symbol = "doc.text";
      apps = [
        "com.apple.Pages"
        "com.apple.Numbers"
        "com.apple.Keynote"
        "com.apple.TextEdit"
      ];
    };
    M = {
      symbol = "play.rectangle";
      apps = [
        "com.valvesoftware.steam"
        "org.prismlauncher.PrismLauncher"
        "com.apple.games"
        "com.apple.Chess"
        "com.apple.Music"
        "com.apple.logic10"
        "com.apple.podcasts"
        "com.apple.VoiceMemos"
        "com.apple.TV"
      ];
      # Playback keeps the player's aspect ratio and native placement.
      floatingApps = [ "io.mpv" ];
    };
    N = {
      symbol = "note.text";
      apps = [
        "com.apple.iCal"
        "com.apple.reminders"
        "com.apple.Notes"
        "notion.id"
        "com.apple.freeform"
        "com.apple.journal"
        "com.apple.iBooksX"
        "com.apple.news"
      ];
    };
    P = {
      symbol = "photo";
      apps = [
        "com.apple.Photos"
        "com.apple.PhotoBooth"
        "com.apple.GenerativePlaygroundApp"
      ];
    };
    T = {
      symbol = "terminal";
      apps = [ "com.apple.Terminal" ];
    };
    E = {
      symbol = "curlybraces";
      apps = [
        "com.todesktop.230313mzl4w4u92"
        "com.apple.dt.Xcode"
      ];
    };
    A = {
      symbol = "sparkles";
      apps = capabilityIds [ "codex" ];
    };
    S = {
      symbol = "bubble.left.and.bubble.right";
      apps = [
        "com.apple.MobileSMS"
        "net.whatsapp.WhatsApp"
        "com.apple.mail"
        "com.apple.FaceTime"
        "com.apple.mobilephone"
      ]
      ++ capabilityIds [
        "signal"
        "teams"
      ];
    };
    Z = {
      symbol = "video";
      # Zoom owns the geometry of the meeting, sharing and attendee windows.
      layout = "floating";
    };
  };

  # Order determines Rift's zero-based shortcut targets.
  workspaces =
    map (number: { name = toString number; }) (lib.range 1 sharedWorkspaces.numberedCount)
    ++ map (
      name:
      {
        inherit name;
      }
      // lib.optionalAttrs (sharedWorkspaces.layouts ? ${name}) {
        layout = riftLayouts.${sharedWorkspaces.layouts.${name}};
      }
      // namedWorkspacePolicy.${name}
    ) sharedWorkspaces.named;

  workspaceNames = map (workspace: workspace.name) workspaces;
  terminalKey = "Ctrl + Alt + Enter";
  workspaceKeys = lib.mergeAttrsList (
    lib.imap0 (index: workspace: {
      "Alt + ${workspace.name}".switch_to_workspace = index;
      "Alt + Shift + ${workspace.name}".move_window_to_workspace = {
        workspace = index;
        follow = false;
      };
    }) workspaces
  );

  # Keep utility windows within the current task with their native geometry.
  # Finder, Preview, secondary browsers and unknown apps use Rift's normal
  # manageability and current-workspace assignment.
  contextualFloats = [
    "com.apple.Passwords"
    "com.apple.keychainaccess"
    "com.apple.systempreferences"
    "com.apple.ActivityMonitor"
    "com.apple.calculator"
    "com.apple.Dictionary"
    "com.apple.AddressBook"
    "com.apple.clock"
    "com.apple.weather"
    "com.apple.stocks"
    "com.apple.Maps"
    "com.apple.findmy"
    "com.apple.Home"
    "com.apple.shortcuts"
    "com.apple.Stickies"
    "com.apple.Image_Capture"
    "com.apple.FontBook"
    "com.apple.DiskUtility"
    "com.apple.audio.AudioMIDISetup"
    "com.apple.Console"
    "com.apple.SystemProfiler"
    "com.apple.ColorSyncUtility"
    "com.apple.DigitalColorMeter"
    "com.apple.airport.airportutility"
    "com.apple.VoiceOverUtility"
    "com.apple.printcenter"
    "com.apple.DirectoryUtility"
    "com.apple.wifi.diagnostics"
    "com.apple.QuickTimePlayerX"
    "com.apple.DVDPlayer"
    "com.apple.ScreenContinuity"
    "com.wooting.wootility"
    "com.wireguard.macos"
  ]
  ++ capabilityIds [
    "bitwarden"
    "handy"
    "vorssaint"
    "zoom"
  ];

  # Factorio's game bundle is distinct from its launcher.
  unmanagedApps = [ "com.factorio" ];

  rulesFor = ids: effects: map (app_id: { inherit app_id; } // effects) ids;

  appPolicies =
    rulesFor contextualFloats { floating = true; }
    ++ rulesFor unmanagedApps { manage = false; }
    ++ lib.concatMap (
      workspace:
      let
        destination = {
          workspace = workspace.name;
          focus = true;
        };
      in
      rulesFor (
        (workspace.apps or [ ]) ++ (sharedWorkspaces.appRoutes.${workspace.name}.darwin or [ ])
      ) destination
      ++ rulesFor (workspace.floatingApps or [ ]) (destination // { floating = true; })
    ) workspaces;

  appRules =
    # Rift chooses one rule. Earlier single-field AX exceptions win ties
    # against app-wide routes and keep native dialogs with their parent.
    [
      {
        ax_subrole = "AXDialog";
        manage = false;
      }
      {
        ax_subrole = "AXSystemDialog";
        manage = false;
      }
      {
        ax_subrole = "AXFloatingWindow";
        manage = false;
      }
      {
        ax_role = "AXSheet";
        manage = false;
      }
      # Zen publishes the extension title after creating the window.
      # This rule wins over the main-window route once that title arrives.
      {
        app_id = zenId;
        title_regex = "^Extension: [(]Bitwarden Password Manager[)](?: - .*)?$";
        floating = true;
        size = {
          w = 480.0;
          h = 630.0;
        };
        position = {
          x = 0.5;
          y = 0.5;
        };
      }
    ]
    ++ rulesFor (capabilityIds [ "zoom" ]) {
      title_regex = "^Zoom Workplace$";
      workspace = "Z";
      floating = true;
      focus = true;
    }
    ++ rulesFor [ zenId "org.mozilla.firefox" ] {
      title_regex = "^Picture-in-Picture$";
      floating = true;
      position = {
        x = 1.0;
        y = 1.0;
      };
    }
    ++ appPolicies;
in
{
  assertions = [
    {
      assertion = lib.allUnique workspaceNames;
      message = "Rift workspace names and generated workspace shortcuts must be unique.";
    }
    {
      assertion =
        !(base.keys ? ${terminalKey})
        && !(workspaceKeys ? ${terminalKey})
        && lib.all (key: !(base.keys ? ${key})) (builtins.attrNames workspaceKeys);
      message = "A static Rift key binding conflicts with a generated workspace shortcut.";
    }
    {
      assertion = lib.allUnique (map (rule: lib.toLower rule.app_id) appPolicies);
      message = "A Rift bundle ID has more than one app-wide window policy.";
    }
  ];

  # LaunchServices can open a directory in a new Ghostty window, including
  # when the app is already running.
  programs.ghostty.settings.macos-dock-drop-behavior = "new-window";

  programs.rift = {
    enable = true;
    settings = lib.recursiveUpdate base {
      settings.ui.menu_bar.workspace_symbols = builtins.listToAttrs (
        map (name: lib.nameValuePair name namedWorkspacePolicy.${name}.symbol) sharedWorkspaces.named
      );
      keys = workspaceKeys // {
        ${terminalKey}.exec = [
          "/usr/bin/open"
          "-b"
          ghosttyId
          config.home.homeDirectory
        ];
      };
      virtual_workspaces = {
        default_workspace_count = builtins.length workspaces;
        workspace_names = workspaceNames;
        workspace_rules = lib.concatMap (
          workspace:
          lib.optional (workspace ? layout) {
            workspace = workspace.name;
            inherit (workspace) layout;
          }
        ) workspaces;
        app_rules = appRules;
      };
    };
  };
}
