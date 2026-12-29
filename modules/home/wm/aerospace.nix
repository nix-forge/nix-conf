{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ../macos/application-capabilities.nix
    ../macos/applications.nix
  ];

  # The graphical process must use the same copied bundle as Spotlight. Keep
  # the package's CLI for IPC and let launchd supervise the copied executable.
  launchd.agents.aerospace.config.Program = lib.mkIf config.macos.applications.enable (
    lib.mkForce "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/AeroSpace.app/Contents/MacOS/AeroSpace"
  );

  programs.aerospace = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    launchd.enable = true;

    settings = {
      config-version = 2;

      after-login-command = [ ];
      after-startup-command = [ ];

      start-at-login = true;
      auto-reload-config = true;

      enable-normalization-flatten-containers = true;
      enable-normalization-opposite-orientation-for-nested-containers = true;

      accordion-padding = 30;
      default-root-container-layout = "tiles";
      default-root-container-orientation = "auto";

      on-focused-monitor-changed = [ "move-mouse monitor-lazy-center" ];
      on-mode-changed = [ ];

      automatically-unhide-macos-hidden-apps = false;
      persistent-workspaces = [
        "1"
        "2"
        "3"
        "4"
        "5"
        "6"
        "7"
        "8"
        "9"
        "B"
        "C"
        "D"
        "M"
        "N"
        "P"
        "T"
      ];

      focus-follows-mouse.enabled = false;
      key-mapping.preset = "qwerty";

      gaps = {
        inner = {
          horizontal = 0;
          vertical = 0;
        };
        outer = {
          left = 0;
          bottom = 0;
          top = 0;
          right = 0;
        };
      };

      mode.main.binding = {
        # Fullscreen without outer gaps.
        alt-shift-f = "fullscreen --no-outer-gaps";

        alt-slash = "layout tiles horizontal vertical";
        alt-comma = "layout accordion horizontal vertical";

        alt-h = "focus left";
        alt-j = "focus down";
        alt-k = "focus up";
        alt-l = "focus right";

        alt-shift-h = "move left";
        alt-shift-j = "move down";
        alt-shift-k = "move up";
        alt-shift-l = "move right";

        alt-minus = "resize smart -50";
        alt-equal = "resize smart +50";

        alt-1 = "workspace 1";
        alt-2 = "workspace 2";
        alt-3 = "workspace 3";
        alt-4 = "workspace 4";
        alt-5 = "workspace 5";
        alt-6 = "workspace 6";
        alt-7 = "workspace 7";
        alt-8 = "workspace 8";
        alt-9 = "workspace 9";
        alt-b = "workspace B";
        alt-c = "workspace C";
        alt-d = "workspace D";
        alt-m = "workspace M";
        alt-n = "workspace N";
        alt-p = "workspace P";
        alt-t = "workspace T";

        alt-shift-1 = "move-node-to-workspace 1";
        alt-shift-2 = "move-node-to-workspace 2";
        alt-shift-3 = "move-node-to-workspace 3";
        alt-shift-4 = "move-node-to-workspace 4";
        alt-shift-5 = "move-node-to-workspace 5";
        alt-shift-6 = "move-node-to-workspace 6";
        alt-shift-7 = "move-node-to-workspace 7";
        alt-shift-8 = "move-node-to-workspace 8";
        alt-shift-9 = "move-node-to-workspace 9";
        alt-shift-b = "move-node-to-workspace B";
        alt-shift-c = "move-node-to-workspace C";
        alt-shift-d = "move-node-to-workspace D";
        alt-shift-m = "move-node-to-workspace M";
        alt-shift-p = "move-node-to-workspace P";
        alt-shift-t = "move-node-to-workspace T";

        alt-tab = "workspace-back-and-forth";
        alt-shift-tab = "move-workspace-to-monitor --wrap-around next";

        alt-shift-semicolon = "mode service";
        alt-shift-r = "reload-config";
      };

      # Service mode mirrors the current upstream default for layout maintenance.
      mode.service.binding = {
        esc = [
          "reload-config"
          "mode main"
        ];
        r = [
          "flatten-workspace-tree"
          "mode main"
        ];
        f = [
          "layout floating tiling"
          "mode main"
        ];
        backspace = [
          "close-all-windows-but-current"
          "mode main"
        ];
        alt-shift-h = [
          "join-with left"
          "mode main"
        ];
        alt-shift-j = [
          "join-with down"
          "mode main"
        ];
        alt-shift-k = [
          "join-with up"
          "mode main"
        ];
        alt-shift-l = [
          "join-with right"
          "mode main"
        ];
      };
    };
  };

  macos.applicationCapabilities.apps.aerospace = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = lib.mkDefault config.programs.aerospace.enable;
    bundle = "AeroSpace.app";
    bundleId = "bobko.aerospace";
    features = {
      windowManagement = {
        enable = lib.mkDefault true;
        service = "accessibility";
        reason = "Manage windows using AeroSpace";
        source = "https://github.com/nikitabobko/AeroSpace/blob/main/dev-docs/development.md";
        instruction = "Move and focus a disposable window using the configured AeroSpace shortcuts.";
      };
    };
  };
}
