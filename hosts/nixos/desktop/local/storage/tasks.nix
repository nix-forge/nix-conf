# Agents and people leave a folder per task behind: clones, build output, notes.
# This module gives them one place outside snapshots and clears it by age.
{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  inherit (import ./.storage-roles.nix) scratchRoot workMount;
  cfg = config.hardware.storage.encryptedRoot;
  inherit (cfg.capacity) tasks;
  user = config.system.primaryUser;
  account = config.users.users.${user};
  home = config.home-manager.users.${user};
  worktrees = home.programs.dev-worktree;
  userScratch = "${scratchRoot}/${user}";
  stateDirectory = "${home.xdg.stateHome}/desktop-tasks";
  archiveDirectory = "${home.xdg.stateHome}/task-archive";
  days = value: value * 24 * 60 * 60;
  policy = pkgs.writeText "desktop-tasks.json" (
    builtins.toJSON {
      inherit (tasks) roots;
      inherit stateDirectory archiveDirectory;
      sweepSeconds = days tasks.sweepDays;
      retireSeconds = days tasks.retireDays;
      holdSeconds = days tasks.holdDays;
      noticeSeconds = days tasks.noticeDays;
      # More than this after the sweep is a decision for a person.
      archiveBytes = 4 * 1024 * 1024 * 1024;
      # A clone made with --shared or --reference reads another one's objects.
      borrowers = [ worktrees.developerRoot ];
      unitDirectories = [
        "/etc/systemd/system"
        "/etc/systemd/user"
        "/run/systemd/system"
        "/run/systemd/transient"
        "/run/user/${toString account.uid}/systemd"
        "${home.xdg.configHome}/systemd/user"
      ];
    }
  );
  command = writeShellApplication {
    name = "desktop-tasks";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.gnutar
      pkgs.libnotify
      pkgs.zstd
    ];
    text = ''exec ${lib.getExe' pkgs.workstation-runtime.desktopStorageRuntime "desktop-tasks"} ${policy} "$@"'';
  };
  root = lib.types.submodule {
    options = {
      path = lib.mkOption {
        type = lib.types.str;
        description = "Directory that holds the folders. A missing one is skipped.";
      };
      depth = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1;
        description = "How many levels below the path each folder is.";
      };
      action = lib.mkOption {
        type = lib.types.enum [
          "retire"
          "sweep"
          "cache"
        ];
        description = ''
          `retire` removes rebuildable files and later the folder, `sweep`
          removes rebuildable files only, and `cache` removes each idle folder
          without saving anything.
        '';
      };
      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Names directly below the path that are left alone.";
      };
    };
  };
in
{
  options.hardware.storage.encryptedRoot.capacity.tasks = {
    directory = lib.mkOption {
      type = lib.types.str;
      default = "${userScratch}/tasks";
      defaultText = lib.literalMD "`tasks` in the primary user's scratch directory";
      description = "Where new task folders belong. It is in neither snapshots nor backups.";
    };
    roots = lib.mkOption {
      type = lib.types.listOf root;
      default = [
        {
          path = tasks.directory;
          action = "retire";
        }
        {
          path = userScratch;
          action = "retire";
        }
        # Used before the scratch directory had a place for tasks.
        {
          path = "${worktrees.developerRoot}/task-artifacts";
          action = "retire";
        }
        # Cargo keeps one directory per workspace and never removes any, nor
        # the old variants of each crate in a workspace that is still in use.
        {
          path = "${userScratch}/cargo-intermediates";
          depth = 2;
          action = "cache";
        }
        # APPLICATION/PROJECT/CHECKOUT; dev-worktree reports on the checkouts.
        {
          path = worktrees.worktreeRoot;
          depth = 3;
          action = "sweep";
        }
      ];
      defaultText = lib.literalMD "the scratch directory, Cargo's build directories and the managed worktrees";
      description = ''
        Directories whose folders are cleaned up by age. A root inside another
        one follows its own rules. A folder that contains `.keep-task` or
        `.keep-gc-roots` is left alone, as is one that a program, mount,
        service, checkout or other repository still uses.
      '';
    };
    sweepDays = lib.mkOption {
      type = lib.types.ints.positive;
      default = 14;
      description = "Days without a new or changed file after which rebuildable files go.";
    };
    retireDays = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30;
      description = ''
        Days without a new or changed file after which a folder is retired.
        Everything left in it is archived in `~/.local/state/task-archive`
        first, unless that is more than 4 GiB: then it is kept and reported.
      '';
    };
    holdDays = lib.mkOption {
      type = lib.types.ints.positive;
      default = 7;
      description = "Days a retired folder can be restored whole before it is deleted.";
    };
    noticeDays = lib.mkOption {
      type = lib.types.ints.positive;
      default = 7;
      description = "Days between the first summary that names a location and the first removal there.";
    };
  };
  config = lib.mkIf cfg.capacity.enable {
    assertions = [
      {
        assertion = tasks.sweepDays <= tasks.retireDays;
        message = "Task folders must lose their rebuildable files no later than they retire.";
      }
      {
        assertion = lib.all (
          root: lib.hasPrefix "/" root.path && !lib.hasInfix "/../" "${root.path}/"
        ) tasks.roots;
        message = "Task cleanup locations must be absolute and free of parent references.";
      }
    ];
    environment.systemPackages = [ command ];
    system.build.desktopTasksPolicy = policy;
    hardware.storage.encryptedRoot.health.probes.task-cleanup = {
      receipt = "${stateDirectory}/last-run.json";
      maxAgeSeconds = 3 * 24 * 60 * 60;
    };
    systemd = {
      services.desktop-tasks = {
        description = "Clean up idle task folders";
        unitConfig.RequiresMountsFor = [ workMount ];
        serviceConfig = {
          Type = "oneshot";
          User = user;
          Group = account.group;
          ExecStart = "${lib.getExe command} run";
          # The first removals cover months of build output.
          TimeoutStartSec = "6h";
          UMask = "0077";
          Nice = 19;
          IOSchedulingClass = "idle";
          NoNewPrivileges = true;
        };
      };
      timers.desktop-tasks = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          # After the nightly backup.
          OnCalendar = "04:30";
          # The first receipt should not wait for the night: health checks and
          # the first summary read it.
          OnActiveSec = "15m";
          Persistent = true;
          RandomizedDelaySec = "30m";
        };
      };
      user.services.desktop-tasks-summary = {
        description = "Show the weekly task cleanup summary";
        after = [ "graphical-session.target" ];
        requisite = [ "graphical-session.target" ];
        unitConfig.ConditionUser = user;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe command} summary";
        };
      };
      user.timers.desktop-tasks-summary = {
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        timerConfig = {
          OnCalendar = "Sun 10:00";
          Persistent = true;
        };
      };
    };
  };
}
