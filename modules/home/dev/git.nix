{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
  inherit (config.programs.git) credentialStore;
  mkDefaults = import ../.mk-defaults.nix lib;
  gitPackage = pkgs.git.override {
    osxkeychainSupport = isDarwin;
    withLibsecret = isLinux && credentialStore.enable;
  };
in
{
  options.programs.git.credentialStore.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Keep HTTPS credentials in the OS store: Keychain on macOS, Secret Service
      on Linux. Disable on headless Linux hosts without a Secret Service.
    '';
  };

  config.programs.git = {
    enable = lib.mkDefault true;

    package = lib.mkDefault gitPackage;

    lfs.enable = lib.mkDefault true;

    ignores = [
      "*~"
      "*.swp"
      # Shared checkouts and archives can carry Finder metadata onto Linux.
      ".DS_Store"
    ]
    ++ lib.optionals config.programs.direnv.enable [ ".direnv/" ];

    settings = mkDefaults (
      {
        alias = {
          last = "log -1 HEAD";
          lg = "log --graph --decorate --oneline";
          st = "status --short --branch";
        };
        init.defaultBranch = "main";
        fetch = {
          prune = true;
          pruneTags = true;
          writeCommitGraph = true;
          recurseSubmodules = "on-demand";
          showForcedUpdates = true;
        };
        commit = {
          status = true;
          verbose = true;
        };

        rerere.enabled = true;

        pull.rebase = true;
        branch.autoSetupRebase = "always";
        rebase = {
          autosquash = true;
          updateRefs = true;
          rescheduleFailedExec = true;
        };
        merge = {
          conflictStyle = "zdiff3";
          stat = true;
        };
        push = {
          followTags = true;
          autoSetupRemote = true;
          default = "simple";
        };
        core = {
          autocrlf = "input";
          editor = lib.mkIf (config.home.sessionVariables ? EDITOR) (
            lib.mkDefault config.home.sessionVariables.EDITOR
          );
          whitespace = "trailing-space,space-before-tab";
          abbrev = 12;
        }
        // lib.optionalAttrs isDarwin {
          fsmonitor = true;
          precomposeUnicode = true;
        };

        color.ui = "auto";
        feature.manyFiles = true;
        gc.writeCommitGraph = true;
        index.threads = 0;
        maintenance.strategy = "incremental";
        transfer.credentialsInUrl = "die";
        diff = {
          algorithm = "histogram";
          colorMoved = "zebra";
          renames = true;
          submodule = "log";
        };
        status = {
          aheadBehind = true;
          submoduleSummary = true;
        };
        help.autocorrect = "prompt";
        tag.sort = "version:refname";
        branch.sort = "-committerdate";
      }
      // lib.optionalAttrs (isDarwin && credentialStore.enable) { credential.helper = "osxkeychain"; }
      // lib.optionalAttrs (isLinux && credentialStore.enable) {
        credential.helper = lib.getExe' gitPackage "git-credential-libsecret";
      }
    );
  };

  config.programs.delta = {
    enable = lib.mkDefault true;
    enableGitIntegration = lib.mkDefault true;
    options = mkDefaults {
      line-numbers = true;
      true-color = "always";
      navigate = true;
      side-by-side = true;
      features = "decorations";
    };
  };
}
