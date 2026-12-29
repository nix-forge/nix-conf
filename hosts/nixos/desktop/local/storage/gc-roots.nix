{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  cfg = config.hardware.storage.encryptedRoot;
  inherit (cfg.capacity) roots;
  user = config.system.primaryUser;
  inherit (config.home-manager.users.${user}.xdg) cacheHome stateHome;
  inherit (config.home-manager.users.${user}.home) homeDirectory;
  stateDirectory = "/var/lib/desktop-storage";
  autoRoots = "/nix/var/nix/gcroots/auto";
  # Root scans read every registered link, so access time is left out. Creation
  # time keeps a new record whose files carry an older modification time.
  age = "bmBM:${toString roots.retentionDays}d";
  expiryEnabled = roots.expirePrefixes != [ ];
  plainDirectory =
    path:
    lib.hasPrefix "/" path
    && path != "/"
    && path != "/nix"
    && !lib.hasPrefix "/nix/" path
    && !lib.any (part: part == "." || part == "..") (lib.splitString "/" path);
  expiryPolicy = pkgs.writeText "desktop-root-expiry.json" (
    builtins.toJSON {
      inherit stateDirectory autoRoots;
      storeDirectory = builtins.storeDir;
      maxAgeSeconds = roots.retentionDays * 24 * 60 * 60;
      prefixes = roots.expirePrefixes;
      # The user's Nix profile and Home Manager generation are registered the
      # same way and may be older than the limit while in use.
      excludePrefixes = roots.excludePrefixes ++ [
        "${stateHome}/nix"
        "${stateHome}/home-manager"
        # Development shells of current projects, however old their last change.
        "${cacheHome}/direnv"
      ];
    }
  );
  expiry = writeShellApplication {
    name = "desktop-root-expiry";
    text = ''exec ${lib.getExe' pkgs.workstation-runtime.desktopStorageRuntime "desktop-root-expiry"} ${expiryPolicy} "$@"'';
  };
in
{
  options.hardware.storage.encryptedRoot.capacity.roots = {
    retentionDays = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30;
      description = "Days after which build records and registered out-links stop protecting store paths.";
    };
    expirePrefixes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        stateHome
        cacheHome
        "${homeDirectory}/Developer"
        "${homeDirectory}/Worktrees"
      ];
      defaultText = lib.literalMD "the primary user's state, cache, `Developer` and `Worktrees` directories";
      description = ''
        Directories whose out-links stop being collector roots after
        retentionDays. The links and every other file stay in place. An empty
        file named `.keep-gc-roots` keeps the out-links in its directory and
        below, for a deployment or rollback point that must outlive the limit.
        It has no effect in the build and source records that this module ages
        whole; copy what must stay elsewhere.
      '';
    };
    excludePrefixes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Directories below expirePrefixes whose out-links are kept registered.";
    };
  };
  config = lib.mkIf cfg.capacity.enable {
    assertions = [
      {
        assertion = lib.all plainDirectory (roots.expirePrefixes ++ roots.excludePrefixes);
        message = "Root expiry directories must be absolute, free of dot components, and outside the Nix store and state.";
      }
    ];
    environment.systemPackages = lib.optional expiryEnabled expiry;
    system.build.desktopRootExpiryPolicy = expiryPolicy;
    hardware.storage.encryptedRoot.health.probes.root-expiry = lib.mkIf expiryEnabled {
      receipt = "${stateDirectory}/root-expiry.json";
      maxAgeSeconds = 3 * 24 * 60 * 60;
    };
    systemd = {
      # Producers: the linux-build recipe and the Mac source runner keep one
      # directory of receipts and collector roots per run and never prune it.
      # Removable when both prune their own records.
      user.tmpfiles.users.${user}.rules = [
        "e %S/nix-conf/builds - - - ${age}"
        "e %S/nix-conf/mac-source-runs - - - ${age}"
      ];
      # The job service that wrote this tree is gone and left directories owned
      # by root, so the system instance ages it. Remove once the tree is empty.
      tmpfiles.settings."10-desktop-retired-roots"."${stateHome}/workstation-jobs".e.age = age;
      services = lib.mkIf expiryEnabled {
        desktop-root-expiry = {
          description = "Deregister aged out-links under declared directories";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe expiry} expire";
            # Retention waits for this unit, and a oneshot has no default limit.
            TimeoutStartSec = "10min";
            UMask = "0077";
            Nice = 15;
            # Only the registrations and the receipt are writable; the links
            # themselves stay where their owner put them.
            ProtectSystem = "strict";
            ProtectHome = "read-only";
            ReadWritePaths = [
              stateDirectory
              autoRoots
            ];
          };
        };
        # Expired roots release generations, so each retention run starts with one.
        desktop-generation-retention = {
          wants = [ "desktop-root-expiry.service" ];
          after = [ "desktop-root-expiry.service" ];
        };
      };
    };
  };
}
