{
  config,
  inputs,
  lib,
  pkgs,
  myLib,
  osConfig ? null,
  ...
}:
let
  inherit (pkgs.workstation-runtime) idleInhibitor;
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  systemdUtils = import (pkgs.path + "/nixos/lib/utils.nix") {
    inherit lib pkgs;
    config = { };
  };
  hypr = import ./.hypr.nix { inherit config lib; };
  cfg = config.desktop.idle;
  hyprlandPackage = myLib.desktop.resolveHyprlandPackage { inherit config pkgs osConfig; };
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  nixosOwnsHypridle = osConfig != null && (osConfig.services.hypridle.enable or false);
  stockPackage = if nixosOwnsHypridle then osConfig.services.hypridle.package else pkgs.hypridle;
  # backgroundAppClasses relies on condition retries, where unpatched Hypridle
  # ignores active inhibitors. Package sets with this flake's overlay carry the
  # patch already.
  repairedPackage =
    if
      lib.any (patch: lib.hasSuffix "hypridle-condition-inhibitors.patch" (toString patch)) (
        stockPackage.patches or [ ]
      )
    then
      stockPackage
    else
      (import ../../../overlays/temporary { inherit inputs pkgs; }).apply "hypridle-condition-inhibitors"
        stockPackage;
  hypridleCommand =
    package:
    systemdUtils.escapeSystemdExecArgs [
      (lib.getExe package)
      "-c"
      "${config.xdg.configHome}/hypr/hypridle.conf"
    ];
  sessionLockUnit = "desktop-session-lock";
  hyprlock = [
    (lib.getExe config.programs.hyprlock.package)
    "--config"
    "${config.xdg.configHome}/hypr/hyprlock.conf"
  ];
  # A locker that cannot start must not leave the session open, so Hyprlock follows it. One
  # that ended while the session was locked leaves the lock with the compositor, which gives
  # it to another client only when told to.
  lockerWithFallback = writeShellApplication {
    name = "${sessionLockUnit}-locker";
    text = ''
      status=0
      ${lib.escapeShellArgs cfg.locker} || status=$?
      if ((status == 0)); then
        exit 0
      fi
      echo "The locker ended with status $status; continuing with Hyprlock" >&2
      allow_restore() {
        ${hyprctl} eval "hl.config({misc={allow_session_lock_restore=$1}})" || true
      }
      allow_restore true
      status=0
      ${lib.escapeShellArgs hyprlock} || status=$?
      allow_restore false
      exit "$status"
    '';
  };
  sessionClient = writeShellApplication {
    name = "${sessionLockUnit}-client";
    text =
      myLib.templates.renderText
        {
          name = "desktop-session-lock-client.sh";
          text = ''
            # shellcheck shell=bash
            exec @runtime@ client "$@" @locker@
          '';
        }
        {
          runtime = lib.getExe' idleInhibitor "desktop-session-lock";
          locker = lib.escapeShellArgs (
            if cfg.locker == [ ] then hyprlock else [ (lib.getExe lockerWithFallback) ]
          );
        };
  };
  sessionLock = writeShellApplication {
    name = sessionLockUnit;
    text =
      myLib.templates.renderText
        {
          name = "desktop-session-lock.sh";
          text = ''
            # shellcheck shell=bash
            exec @runtime@ @systemctl@ @systemd_escape@ @hyprctl@ @ipc_timeout@ "$@"
          '';
        }
        {
          runtime = lib.getExe' idleInhibitor "desktop-session-lock";
          systemctl = lib.getExe' pkgs.systemd "systemctl";
          systemd_escape = lib.getExe' pkgs.systemd "systemd-escape";
          hyprctl = lib.getExe' hyprlandPackage "hyprctl";
          ipc_timeout = toString cfg.recoveryIpcTimeoutSeconds;
        };
  };
  hyprctl = lib.getExe' hyprlandPackage "hyprctl";
  loginctl = lib.getExe' pkgs.systemd "loginctl";
  systemctl = lib.getExe' pkgs.systemd "systemctl";
  filterNativeInhibitors = cfg.backgroundAppClasses != [ ];
  inhibitorCheck = writeShellApplication {
    name = "desktop-idle-inhibit-check";
    runtimeInputs = [ hyprlandPackage ];
    text = ''
      exec ${lib.getExe idleInhibitor} "$@"
    '';
  };
  screenCondition = lib.optionalAttrs filterNativeInhibitors {
    condition_cmd = "${lib.getExe inhibitorCheck} screen -- ${lib.escapeShellArgs cfg.backgroundAppClasses}";
    condition_retry = 5;
  };
  wipeCommand = lib.optionalString (
    (config.desktop.clipboard.enable or false) && (config.desktop.clipboard.wipeOnLock or false)
  ) "${lib.getExe pkgs.cliphist} wipe";
  onLockCommand = lib.concatStringsSep "; " (
    lib.filter (command: command != "" && command != "true") [
      wipeCommand
      cfg.onLockCommand
    ]
    ++ cfg.lockCommands
  );
  wakeDisplays = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
in
{
  options.desktop.idle = {
    enable = lib.mkEnableOption "Hypridle lock, DPMS, and suspend policy";

    package = lib.mkOption {
      type = lib.types.package;
      default = if cfg.backgroundAppClasses == [ ] then stockPackage else repairedPackage;
      defaultText = lib.literalMD ''
        NixOS's `services.hypridle.package` when it owns the unit, otherwise
        `pkgs.hypridle`; patched when {option}`desktop.idle.backgroundAppClasses` is set
      '';
      description = ''
        Hypridle run by this policy, including by a NixOS-owned unit. The patched
        default is only reviewed against this flake's Nixpkgs revision; set the
        package yourself when using another one with background applications.
      '';
    };

    backgroundAppClasses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Exact Hyprland window classes whose native Wayland idle inhibitors
        may defer suspend but not automatic locking or display sleep.
        Other windows retain their native inhibition. D-Bus screen inhibitors
        are unaffected. Requires Hyprland and its clients IPC interface, and a
        {option}`desktop.idle.package` that rechecks inhibitors before retrying
        a condition, as the default does.
      '';
    };

    locker = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Command and arguments of the session locker; empty for Hyprlock. It must
        lock through ext-session-lock, stay in the foreground, and exit with
        status 0 only when the user has unlocked the session. Hyprlock takes over
        after any other status, also from a session that stayed locked.
      '';
    };

    suspendAllowed = lib.mkOption {
      type = lib.types.bool;
      readOnly = true;
      internal = true;
      default =
        osConfig == null
        || (lib.attrByPath [ "systemd" "sleep" "settings" "Sleep" "AllowSuspend" ] "yes" osConfig) != "no";
      description = "Whether the host permits suspend.";
    };

    recoveryIpcTimeoutSeconds = lib.mkOption {
      type = lib.types.ints.between 1 60;
      default = 5;
      description = "Maximum duration of each compositor call during explicit lock recovery.";
    };

    lockAfterSeconds = lib.mkOption {
      type = lib.types.ints.between 30 3600;
      default = 300;
      description = "Idle time before requesting the logind session lock.";
    };

    displayOffAfterSeconds = lib.mkOption {
      type = lib.types.ints.between 45 7200;
      default = 330;
      description = "Idle time before DPMS turns off the outputs.";
    };

    lockedDisplayOffAfterSeconds = lib.mkOption {
      type = lib.types.ints.between 10 300;
      default = 30;
      description = ''
        Input idle time before turning off outputs while the locker is running,
        even when applications inhibit idle. Already-idle sessions retry the
        lock check every five seconds. Input wakes the display for unlocking.
      '';
    };

    suspendAfterSeconds = lib.mkOption {
      type = lib.types.ints.between 60 14400;
      default = 900;
      description = "Idle time before system suspend.";
    };

    onLockCommand = lib.mkOption {
      type = lib.types.str;
      default = "true";
      description = ''
        Extra user-session command run after locking. Use it for state that
        must be cleared at the lock boundary, such as shell-owned clipboard
        history.
      '';
    };

    lockCommands = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional desktop feature commands run when the locker confirms the session is locked.";
    };

    unlockCommands = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Desktop feature commands run after the locker unlocks and the outputs wake.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = isLinux;
        message = "desktop.idle is supported on Linux only.";
      }
      {
        assertion = config.wayland.windowManager.hyprland.enable;
        message = "desktop.idle requires Hyprland for its display power policy.";
      }
      {
        assertion = config.wayland.windowManager.hyprland.configType == "lua";
        message = "desktop.idle drives display power through Hyprland's Lua dispatchers; set configType to lua.";
      }
      {
        assertion = config.programs.hyprlock.enable;
        message = "desktop.idle requires programs.hyprlock.enable for its session lock.";
      }
      {
        assertion = cfg.lockAfterSeconds < cfg.displayOffAfterSeconds;
        message = "desktop.idle must lock before it turns off the display.";
      }
      {
        assertion = cfg.displayOffAfterSeconds < cfg.suspendAfterSeconds;
        message = "desktop.idle must turn off displays before suspend.";
      }
    ];

    programs.hyprlock.enable = lib.mkDefault true;

    # The locker must survive idle-daemon restarts and declarative activation.
    # Display-specific instances preserve independent compositor connections.
    systemd.user.services."${sessionLockUnit}@" = {
      Unit = {
        Description = "Authenticated session lock for %I";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        X-SwitchMethod = "keep-old";
        # Removing this feature must also preserve an existing password prompt.
        # Dependency-driven graphical-session teardown is still permitted.
        RefuseManualStop = true;
        StartLimitIntervalSec = 30;
        StartLimitBurst = 3;
      };
      Service = {
        Type = "exec";
        Environment = [ "WAYLAND_DISPLAY=%I" ];
        ExecStart = "${lib.getExe sessionClient} lock";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };

    home.packages = [
      cfg.package
      sessionLock
    ];

    xdg.configFile."hypr/hypridle.conf".text = lib.hm.generators.toHyprconf {
      attrs = {
        general = {
          lock_cmd = "${lib.getExe sessionLock} lock";
          # Wait for the locker to confirm the lock before logind permits sleep.
          inhibit_sleep = 3;
          before_sleep_cmd = "${loginctl} lock-session";
          after_sleep_cmd = wakeDisplays;
          on_lock_cmd = if onLockCommand == "" then "true" else onLockCommand;
          on_unlock_cmd = lib.concatStringsSep "; " ([ wakeDisplays ] ++ cfg.unlockCommands);
        }
        // lib.optionalAttrs filterNativeInhibitors {
          # Chromium requests a native screen inhibitor even for background
          # work. Check native inhibitors separately for screen and suspend.
          ignore_wayland_inhibit = true;
        };
        listener = [
          (
            {
              timeout = cfg.lockAfterSeconds;
              # Let video playback and other idle inhibitors defer automatic locking.
              ignore_inhibit = false;
              on-timeout = "${loginctl} lock-session";
            }
            // screenCondition
          )
          (
            {
              timeout = cfg.displayOffAfterSeconds;
              on-timeout = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
              on-resume = wakeDisplays;
            }
            // screenCondition
          )
          {
            # Turn off locked displays even while applications prevent sleep.
            # Retry if the short timeout expires before the locker starts.
            timeout = cfg.lockedDisplayOffAfterSeconds;
            ignore_inhibit = true;
            condition_cmd = "${lib.getExe sessionLock} running";
            condition_retry = 5;
            on-timeout = "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
            on-resume = wakeDisplays;
          }
        ]
        ++ lib.optional cfg.suspendAllowed (
          {
            timeout = cfg.suspendAfterSeconds;
            on-timeout = "${systemctl} suspend";
          }
          // lib.optionalAttrs filterNativeInhibitors {
            condition_cmd = "${lib.getExe inhibitorCheck} suspend";
            condition_retry = 5;
          }
        );
      };
    };

    # The stock NixOS unit can start before UWSM imports the XDG environment.
    # Point that unit at this profile's managed configuration explicitly.
    xdg.configFile."systemd/user/hypridle.service.d/50-home-config.conf" = lib.mkIf nixosOwnsHypridle {
      text = ''
        [Service]
        ExecStart=
        ExecStart=${hypridleCommand cfg.package}
      '';
    };

    # A Home Manager-only profile also needs the service and its session hooks.
    systemd.user.services.hypridle = lib.mkIf (!nixosOwnsHypridle) {
      Unit = {
        Description = "Hyprland idle and lock policy";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = hypridleCommand cfg.package;
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    wayland.windowManager.hyprland.settings.bind = lib.mkIf hypr.lua (
      lib.mkAfter [
        (hypr.exec (
          if hypr.macShortcuts then "SUPER + CTRL + Q" else "SUPER + L"
        ) "${loginctl} lock-session")
      ]
    );
  };
}
