{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.security.clamav;
  daemonThreads = config.services.clamav.daemon.settings.MaxThreads;
  validDaemonThreads = builtins.isInt daemonThreads && daemonThreads > 0;
  scheduledScanner = (import ../.runtime-packages.nix pkgs).clamavScanRegularFiles;
  offlineOrder =
    name: extra:
    let
      inherit (config.systemd.services.${name}) after wants;
      withoutUpdater =
        dependencies:
        lib.mkForce (toString (lib.unique (lib.remove "clamav-freshclam.service" dependencies ++ extra)));
    in
    {
      After = withoutUpdater after;
      Wants = withoutUpdater wants;
    };
in
{
  options.security.clamav = {
    enable = lib.mkEnableOption "the ClamAV signature-scanning baseline";
    knownArchiveFixtures = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Manifest of known upstream archive test fixtures, one SHA-256 digest,
        size in bytes and absolute path per line. Recognized archive errors
        are logged for matching contents after submission to the scanner.
      '';
    };
    offlineStartup = lib.mkEnableOption ''
      starting ClamAV with the installed signatures and updating independently
      of scanner startup
    '';
    excludedDirectories = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "/.*[^/]");
      default = [ ];
      description = ''
        Directories the scheduled scan does not enter. On-access scanning is
        configured separately and is unaffected.
      '';
    };
    cargoOutputRoots = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "/.*[^/]");
      default = [ ];
      description = ''
        Directories below which the scheduled scan skips Cargo target
        directories, recognized by their CACHEDIR.TAG and .rustc_info.json.
        Anything able to write those markers below a root can hide from this
        scan.
      '';
    };
    scanWorkers = lib.mkOption {
      type = lib.types.ints.positive;
      default = if validDaemonThreads then lib.min 4 daemonThreads else 1;
      defaultText = lib.literalExpression "lib.min 4 config.services.clamav.daemon.settings.MaxThreads";
      description = ''
        Descriptors the scheduled scan submits to clamd at once. It
        must not exceed MaxThreads; a lower value leaves daemon threads for
        on-access requests.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.clamav = {
      # `clamd` keeps the verified signature database resident for inexpensive
      # local scans.  FreshClam maintains that database, and the scheduled
      # scanner uses the local Unix socket with fd passing rather than exposing
      # a network listener or granting the daemon access to every user file.
      daemon.enable = true;
      daemon.settings.MaxThreads = lib.mkDefault 4;
      updater.enable = true;
      # Notify once the scanner and updater no longer wait on each other.
      updater.settings.NotifyClamd = lib.mkIf cfg.offlineStartup (lib.mkDefault "/etc/clamav/clamd.conf");
      scanner.enable = true;
    };

    # Seed an empty signature database even if the normal update window is
    # hours away. FreshClam retries when networking becomes available.
    systemd.timers.clamav-bootstrap = lib.mkIf cfg.offlineStartup {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        AccuracySec = "1s";
        RandomizedDelaySec = "15s";
        Unit = "clamav-freshclam.service";
      };
    };

    assertions = [
      {
        assertion = validDaemonThreads;
        message = "security.clamav requires services.clamav.daemon.settings.MaxThreads to be a positive Nix integer.";
      }
      {
        assertion = !validDaemonThreads || cfg.scanWorkers <= daemonThreads;
        message = "security.clamav.scanWorkers must not exceed services.clamav.daemon.settings.MaxThreads.";
      }
      {
        assertion =
          !config.services.clamav.clamonacc.enable
          || (
            config.services.clamav.daemon.settings ? OnAccessIncludePath
            && (
              let
                paths = lib.toList config.services.clamav.daemon.settings.OnAccessIncludePath;
              in
              paths != [ ] && lib.all (path: builtins.isString path && lib.hasPrefix "/" path) paths
            )
          );
        message = "ClamAV on-access scanning requires nonempty absolute OnAccessIncludePath entries in host-local configuration.";
      }
    ];

    # The daemon and updater need no access to users' homes, devices, kernel
    # controls, or writable system paths. StateDirectory remains writable to
    # the service account under these restrictions. The scanner and optional
    # on-access monitor are separately constrained below because they must
    # inspect host files or use fanotify.
    systemd.services = {
      # Filter the generated unit dependencies so other declared edges survive.
      clamav-daemon.unitConfig = lib.optionalAttrs cfg.offlineStartup (offlineOrder "clamav-daemon" [ ]);
      clamav-daemon.serviceConfig = {
        # The socket unit remains listening while the daemon stops or retries.
        # Removing its parent directory would unlink that live socket and leave
        # clients unable to connect after a successful daemon recovery.
        RuntimeDirectoryPreserve = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        LockPersonality = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
      }
      // lib.optionalAttrs cfg.offlineStartup {
        Restart = lib.mkDefault "on-failure";
        RestartSec = lib.mkDefault "30s";
      };

      clamav-freshclam.unitConfig = lib.optionalAttrs cfg.offlineStartup {
        StartLimitIntervalSec = lib.mkDefault "1h";
        StartLimitBurst = lib.mkDefault 12;
      };
      clamav-freshclam.serviceConfig = {
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        LockPersonality = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
      }
      // lib.optionalAttrs cfg.offlineStartup {
        Restart = lib.mkDefault "on-failure";
        RestartSec = lib.mkDefault "5min";
        TimeoutStartSec = lib.mkDefault "5min";
      };

      # The scheduled scanner runs as root only to open files and pass their
      # descriptors to the unprivileged daemon. Keep its scan impact low and
      # remove network/device access; host-local configuration selects exactly
      # which data directories it may inspect.
      clamdscan.unitConfig = lib.optionalAttrs cfg.offlineStartup (
        offlineOrder "clamdscan" [ "clamav-daemon.service" ]
      );
      clamdscan.serviceConfig = {
        # Retain regular-file descriptors before submission. clamdscan's
        # pathname walk races cache eviction and reports special files as
        # errors. Remove the client when upstream offers these guarantees.
        ExecStart = lib.mkForce (
          utils.escapeSystemdExecArgs (
            [
              (lib.getExe scheduledScanner)
              "--workers"
              (toString cfg.scanWorkers)
            ]
            ++ lib.optionals (cfg.knownArchiveFixtures != null) [
              "--known-archive-fixtures"
              (toString cfg.knownArchiveFixtures)
            ]
            ++ lib.concatMap (path: [
              "--exclude"
              path
            ]) cfg.excludedDirectories
            ++ lib.concatMap (path: [
              "--skip-cargo-output-under"
              path
            ]) cfg.cargoOutputRoots
            ++ [ config.services.clamav.daemon.settings.LocalSocket ]
            ++ config.services.clamav.scanner.scanDirectories
          )
        );
        NoNewPrivileges = true;
        # The scan includes the host's temporary directories. A private /tmp
        # and /var/tmp would silently replace those inputs with empty trees.
        PrivateTmp = false;
        PrivateDevices = true;
        PrivateNetwork = true;
        ProtectSystem = "full";
        ProtectHome = "read-only";
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        LockPersonality = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
        Nice = 19;
        IOSchedulingClass = "idle";
      };

      # clamonacc starts as root solely for fanotify permission events. Do not
      # enable it generically: the watched path, prevention mode, and latency
      # trade-off are host-local decisions.
      clamav-clamonacc.serviceConfig = lib.mkIf config.services.clamav.clamonacc.enable {
        NoNewPrivileges = true;
        PrivateTmp = true;
        PrivateDevices = true;
        PrivateNetwork = true;
        ProtectSystem = "full";
        ProtectHome = "read-only";
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        LockPersonality = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
      };
    };

    # Do not enable third-party signature feeds or configure PUA/encrypted-file
    # alerts in this shared baseline. They materially alter false-positive
    # behavior and, with on-access prevention, can block legitimate work. A
    # host may add a separately reviewed feed or policy locally.
  };
}
