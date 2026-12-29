{
  config,
  lib,
  pkgs,
  ...
}:
let
  primaryUser = config.users.users.${config.system.primaryUser};
  normalUsers = lib.filterAttrs (_: user: user.isNormalUser or false) config.users.users;
  normalUserHomes = lib.mapAttrsToList (_: user: user.home) normalUsers;
  homeUsers = config.home-manager.users or { };
  onAccessDirectories = lib.concatLists (
    lib.mapAttrsToList (
      name: user:
      let
        directories = homeUsers.${name}.xdg.userDirs or { };
      in
      if directories.enable or false then
        lib.filter (path: path != null) [
          (directories.download or null)
          (directories.desktop or null)
        ]
      else
        [
          "${user.home}/Downloads"
          "${user.home}/Desktop"
        ]
    ) normalUsers
  );
  weeklyScanDirectories = normalUserHomes ++ [
    "/etc"
    "/tmp"
    "/var/lib"
    "/var/tmp"
  ];
in
{
  security.clamav = {
    enable = true;
    offlineStartup = true;
    # Two fewer than clamd's MaxThreads below.
    scanWorkers = 8;
    # Skip local compiler output and container layers: large, constantly
    # rewritten data. This gives up detection there.
    # On-access scanning of Downloads and Desktop is unaffected.
    excludedDirectories = [
      "${config.home-manager.users.${config.system.primaryUser}.xdg.cacheHome}/cargo-build"
      "${primaryUser.home}/.local/share/docker"
      "/var/lib/containerd"
      "/var/lib/docker"
    ];
    cargoOutputRoots = [
      "${primaryUser.home}/Developer"
      "${primaryUser.home}/Worktrees"
    ];
    # The published lzma-sys 0.1.20 crate contains deliberately invalid XZ
    # tests. Pin only the exact files that clamd reports as unscannable.
    knownArchiveFixtures = pkgs.writeText "desktop-clamav-archive-fixtures" (
      let
        inherit (primaryUser) home;
      in
      ''
        5fda04ab3764e6cde78b9974eec4f779acaba7c4e84b36eca3cf77c581b85d27 760045 ${home}/.cargo/registry/cache/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20.crate
        ece3915eacdc4edc296f593b3cb2617cdd888315eada28dcb366a3fda131590a 32 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-0-nonempty_index.xz
        14bbcda4f97f6d3583f36c6a4946d0d0dfb847653175d432ee275d5738d6d9b7 55 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-0cat-alone.xz
        bd3f4dfeae3f4ec3e778809e013859b6b291d18e067c8e9557cc0d4c1009f22e 64 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-0cat-header_magic.xz
        56317222b2ef4743fb18b457c3760094937dacc9fdf18d645c181e5be4b327c6 69 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-0catpad-empty.xz
        c8bc15e7bfb1056d358cbe5f9b6ae86489e277e353f275a79a1c212a09cc56af 64 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-1.xz
        3b0de551b66e8ee65abfaed399e1638de2955aebc882b9585e12d5f93eb21146 64 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-2.xz
        2a05eb3e61e10b862f09ddaf030ee5a04ca4c875b2dac251ef0529a8ddbb61f3 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-3.xz
        8ac58b8fade15875213c116bec05ec78fc659d3cda69116d3aa4dc71557b2d1c 76 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-4.xz
        a76c17d193405f180c3b84c9047ccaf1b4f0483242dda58e7c5070313898f3e9 72 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-5.xz
        f7cc702ce7a2523e9718816b4a5983b05fa8acbb07341df2a5234ce1828731cb 72 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-block_header-6.xz
        b99d620ac64188c4af54e88c79404f153642bed63442a31b642942804f1e1785 64 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-1.xz
        91517a1280b5e52ddaa5a327e7c7f5a045d22db94cdc8a2f79781135f461de12 424 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-2.xz
        e063697abf2d7cbb7271eaffb064484095abbc2397268cbe11897dca8af52427 424 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-3.xz
        8777af9f9c9e3ddca331d0671a7753a219ef01f3b87708bc5129cc619e63c6e6 408 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-4.xz
        2e2759a097712c49a3e93446276cd56ecb748315c0cdec1d8603d8740c0a1494 408 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-5.xz
        646cb3043b6aac6da1540af308a78e6504c7708af54d5815f224f27a58f00919 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-6.xz
        ddd7b265fe96595408d72a6664ac3693de097c0d887a9419c5aff3a7fee83d5e 408 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-7.xz
        85c49abc062cddf535f41347edb368f702c442241ede7276c4d99b0051f19b0e 464 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-lzma2-8.xz
        35ece04169f64180ba2b4fff03f80a3048ba11b3ef4e16a0ce8d9b5c32ce5e9c 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-stream_flags-2.xz
        dde033a0281c2326178e23ace66268dddac8f5d7d2e585ce865c6f3b4e7ed7da 72 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-vli-1.xz
        9eddf417be15f3f7170fdcdadd753c0fe35d22d13377f271319f0c16889b0e4d 76 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/bad-1-vli-2.xz
        acf4e10b6f8e885ca80cf27c36187cafd974af46b42f70a761d969f5c0edbcaf 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/unsupported-block_header.xz
        adb9d23d6645ffa0a4dfd377cb8fb6a01a2622edc1c8bf1ed1ddc91b45b6d5f1 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/unsupported-filter_flags-1.xz
        e7cd859ba5efd8e238fd4bb44724ee3ee27fa2c993cc8794330e97867d137eff 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/unsupported-filter_flags-2.xz
        03b202ddc097d5918b808c2de99b37fbf1d138274998911bff2d514d1a04f109 68 ${home}/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/lzma-sys-0.1.20/xz-5.2/tests/files/unsupported-filter_flags-3.xz
      ''
    );
  };

  services.clamav = {
    # FreshClam is the supported, signature-verified updater. Four-hourly
    # checks provide timely workstation coverage without needlessly polling
    # the public mirror; the timer is jittered below. Keep third-party feeds
    # off until their signing, maintenance, and false-positive behavior have
    # been reviewed for this desktop.
    updater = {
      frequency = 6;
      interval = "*-*-* 00/4:00:00";
    };
    fangfrisch.enable = false;

    daemon.settings = {
      # Only the service account and privileged scanner need the local socket.
      LocalSocketMode = "660";
      # Keep one signature engine in memory during reloads on the desktop.
      ConcurrentDatabaseReload = false;

      # The weekly scan may use eight of these; two stay free so on-access
      # opens are not queued behind it. Weights, not the thread count, keep
      # foreground work ahead under contention.
      MaxThreads = 10;
      MaxQueue = 20;

      # Real-time prevention follows each declared normal user's selected XDG
      # ingress directories, with ordinary defaults for unmanaged accounts. It is recursive and scans write/move events as well
      # as access events; monitoring full homes or / would exhaust inotify
      # watches, cause visible latency, and risk blocking vital files.
      OnAccessIncludePath = lib.mkDefault onAccessDirectories;
      OnAccessPrevention = true;
      OnAccessExtraScanning = true;
    };

    clamonacc.enable = true;

    scanner = {
      # Scan every declared normal user's complete home weekly, which includes
      # every XDG user directory and any user-managed project, application, or
      # executable data. Include the mutable system locations from NixOS's
      # ClamAV baseline; exclude immutable Nix closures and pseudo-filesystems.
      # Downloads and Desktop additionally receive on-access prevention.
      interval = "Sun *-*-* 01:15:00";
      scanDirectories = weeklyScanDirectories;
    };
  };

  systemd.timers = {
    clamav-freshclam.timerConfig = {
      Persistent = false;
      AccuracySec = "5m";
      RandomizedDelaySec = "30m";
    };

    clamdscan.timerConfig = {
      Persistent = true;
      # Give the broad weekly scan an overnight window after FreshClam's
      # midnight check, with only a short delay before the scan begins.
      AccuracySec = "5m";
      RandomizedDelaySec = "15m";
    };
  };

  # Throttle the weekly file walk while allowing clamd to serve on-access scans.
  systemd.services.clamdscan.serviceConfig.MemoryHigh = "4G";

  # clamd does the weekly scan's actual CPU and disk work. Halve its default
  # weights rather than idling it: on-access opens wait on the same daemon. Its
  # units share system-clamav.slice, so the weight that ranks it against builds
  # in system.slice belongs to that slice.
  systemd.slices.system-clamav.sliceConfig = {
    CPUWeight = 50;
    IOWeight = 50;
  };
}
