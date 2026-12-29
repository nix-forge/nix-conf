{
  config,
  lib,
  myLib,
  osConfig ? null,
  pkgs,
  ...
}:
let
  writeShellScript = myLib.writers.writeShellScript { inherit pkgs; };
  homeDirectory = config.home.homeDirectory;
  cfg = config.programs.t3code;
  enabled = cfg.enable && cfg.package != null;
  dictation = config.programs.voiceDictation or { };
  sharesParakeet =
    (dictation.enable or false) && dictation.modelPackage.pname == "parakeet-unified-en-gguf";
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
  useGnomeKeyring = isLinux && (osConfig.services.gnome.gnome-keyring.enable or false);
  codexEnabled = config.programs.codex.enable && config.programs.codex.package != null;
  claudeEnabled = config.programs.claude-code.enable && config.programs.claude-code.package != null;
  opencodeEnabled = config.programs.opencode.enable && config.programs.opencode.package != null;
  codexHome = config.programs.chatgpt.codexHome;
  claudePackage = config.programs.claude-code.finalPackage;
  providerPackages =
    lib.optional codexEnabled config.programs.codex.package
    ++ lib.optional claudeEnabled claudePackage
    ++ lib.optionals opencodeEnabled (
      [ config.programs.opencode.package ] ++ config.programs.opencode.extraPackages
    );
  # Browsers downloaded by T3 or agent tools need these libraries through
  # nix-ld. The Linux package points T3 itself at Nixpkgs Chromium.
  browserLibraries = with pkgs; [
    alsa-lib
    at-spi2-atk
    dbus
    expat
    glib
    libgbm
    libgcc
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    systemdLibs
  ];
  hostLibraryPath = osConfig.environment.sessionVariables.NIX_LD_LIBRARY_PATH or null;
  browserEnvironment = {
    NIX_LD = pkgs.stdenv.cc.bintools.dynamicLinker;
    NIX_LD_LIBRARY_PATH = lib.concatStringsSep ":" (
      [ (lib.makeLibraryPath browserLibraries) ] ++ lib.optional (hostLibraryPath != null) hostLibraryPath
    );
  };
  # Shared Electron needs the supported launcher hint for native URL registration.
  desktopLauncher = writeShellScript "t3code-desktop-launcher" ''
    export T3CODE_DESKTOP_LAUNCHER_PATH="$0"
    export T3CODE_DISABLE_AUTO_UPDATE=1
    export NIX_LD=${lib.escapeShellArg browserEnvironment.NIX_LD}
    export NIX_LD_LIBRARY_PATH=${lib.escapeShellArg browserEnvironment.NIX_LD_LIBRARY_PATH}
    exec ${lib.escapeShellArg (lib.getExe' cfg.package "t3code-desktop")} "$@"
  '';
  # GUI-only metadata repairs must not restart an unchanged persistent backend.
  serverPackage = (cfg.package.serverPackage or cfg.package).override {
    # Resolve providers from the configured client packages below. The official
    # wrapper otherwise puts a different Codex ahead of the service PATH.
    enableCodex = false;
    enableClaude = false;
    enableOpencode = false;
  };
  command = [
    "${serverPackage}/bin/t3"
    "serve"
  ]
  ++ cfg.server.extraArgs;
  serverArgs = [
    "--host"
    "127.0.0.1"
    "--port"
    (toString cfg.server.listenPort)
    "--base-dir"
    "${homeDirectory}/.t3"
  ];
  # Providers belong to the environment's host, including user-selected CLIs.
  # Neither launchd nor the systemd user manager runs a login shell for us.
  environment = {
    HOME = homeDirectory;
    XDG_CONFIG_HOME = config.xdg.configHome;
    XDG_DATA_HOME = config.xdg.dataHome;
    XDG_STATE_HOME = config.xdg.stateHome;
    XDG_CACHE_HOME = config.xdg.cacheHome;
    PATH = lib.concatStringsSep ":" [
      (lib.makeBinPath (
        providerPackages
        ++ [
          pkgs.git
          pkgs.openssh
        ]
      ))
      "${config.home.profileDirectory}/bin"
      "${homeDirectory}/.nix-profile/bin"
      "/etc/profiles/per-user/${config.home.username}/bin"
      "/run/current-system/sw/bin"
      "/usr/bin"
      "/bin"
      "/usr/sbin"
      "/sbin"
    ];
  }
  // lib.optionalAttrs isLinux browserEnvironment
  // lib.optionalAttrs codexEnabled { CODEX_HOME = codexHome; }
  // lib.optionalAttrs claudeEnabled { CLAUDE_CONFIG_DIR = config.programs.claude-code.configDir; }
  // lib.optionalAttrs opencodeEnabled (
    lib.filterAttrs (
      name: _:
      lib.elem name [
        "OPENCODE_CONFIG"
        "OPENCODE_TUI_CONFIG"
      ]
    ) config.home.sessionVariables
  );
  # Upstream's optional environment-file wrapper targets cfg.package. Keep
  # the isolated backend package when loading a Darwin service environment.
  launchdWrapper = (myLib.writers.writeBashTemplate { inherit pkgs; }) {
    name = "t3code-launchd-environment";
    text = ''
      #!@bash@
      # shellcheck shell=bash disable=SC2239
      set -euo pipefail
      set -a
      # shellcheck source=/dev/null
      source @environmentFile@
      set +a
      exec @serverCommand@
    '';
    replacements = {
      bash = lib.getExe pkgs.bash;
      environmentFile = lib.escapeShellArg (toString cfg.server.environmentFile);
      serverCommand = lib.escapeShellArgs command;
    };
  };
in
{
  imports = [ ./codex/.home.nix ];

  options.programs.t3code.server.listenPort = lib.mkOption {
    type = lib.types.port;
    default = 3773;
    description = "Loopback port used by the default managed server arguments.";
  };

  config = lib.mkMerge [
    {
      programs.t3code = {
        enable = lib.mkDefault true;
        server = {
          enable = lib.mkDefault true;
          extraArgs = lib.mkDefault serverArgs;
        };
        # Use the upstream mutable merger, preserving unrelated instances, secrets,
        # model choices and connection state. Keep binary and home selections
        # explicit for consistent provider identity across service and GUI launches.
        userSettings.worktreesDirectory = lib.mkIf (config.programs.dev-worktree.enable or false) (
          lib.mkDefault "${config.programs.dev-worktree.worktreeRoot}/t3"
        );
        userSettings.providerInstances =
          lib.optionalAttrs codexEnabled {
            codex = {
              driver = "codex";
              config = {
                binaryPath = lib.getExe config.programs.codex.package;
                homePath = codexHome;
              };
            };
          }
          // lib.optionalAttrs claudeEnabled {
            claudeAgent = {
              driver = "claudeAgent";
              config.binaryPath = lib.getExe claudePackage;
            };
          }
          // lib.optionalAttrs opencodeEnabled {
            opencode = {
              driver = "opencode";
              config.binaryPath = lib.getExe config.programs.opencode.package;
            };
          };
      };
    }
    (lib.mkIf (enabled && sharesParakeet) {
      # T3 Code 0.1.8 verifies the catalog checksum when it first opens this file.
      home.file.".t3/userdata/speech/models/parakeet-unified-en-0.6b-Q8_0.gguf".source =
        dictation.modelPackage.modelFile;
      programs.t3code.userSettings = {
        speechModelId = "handy-computer/parakeet-unified-en-0.6b-gguf";
        speechModelUnloadTimeout = "min_5";
      };
    })
    (lib.mkIf (enabled && cfg.server.enable) {
      # The Electron app has a separate mutable settings file. When the
      # persistent service owns the state, start Electron as a client of it.
      # The application still owns its saved authenticated connections.
      home.activation.t3codeDesktopSettings =
        lib.hm.dag.entryBetween (if isLinux then [ "reloadSystemd" ] else [ "setupLaunchAgents" ])
          [ "linkGeneration" ]
          (
            lib.hm.generators.mkImpureConfigMerger {
              inherit pkgs;
              format = "json";
              empty = "{}";
              jqOperation = "$dynamic * $static";
              path = "${homeDirectory}/.t3/userdata/desktop-settings.json";
              mode = "600";
              staticSettings = (pkgs.formats.json { }).generate "t3code-desktop-settings.json" (
                {
                  localEnvironmentEnabled = false;
                }
                # Keep Electron's catalog backend consistent across GUI launch environments.
                // lib.optionalAttrs useGnomeKeyring { linuxPasswordStore = "gnome-libsecret"; }
              );
            }
          );
    })
    (lib.mkIf (enabled && isLinux) {
      home.sessionVariables = {
        T3CODE_DESKTOP_LAUNCHER_PATH = "${desktopLauncher}";
      };

      xdg.desktopEntries.t3code = {
        name = "T3 Code";
        exec = "${desktopLauncher} %U";
        icon = "t3code";
        categories = [ "Development" ];
        mimeType = [ "x-scheme-handler/t3code" ];
        terminal = false;
        settings.StartupWMClass = "t3code";
      };

      xdg.mimeApps = {
        enable = true;
        defaultApplications."x-scheme-handler/t3code" = [ "t3code.desktop" ];
      };

      systemd.user.services.t3code = lib.mkIf cfg.server.enable {
        Unit = {
          X-SwitchMethod = "keep-old";
          StartLimitIntervalSec = 300;
          StartLimitBurst = 5;
        };
        Service = {
          ExecStart = lib.mkForce (lib.escapeShellArgs command);
          Environment = lib.mapAttrsToList (name: value: "${name}=${value}") environment;
          WorkingDirectory = homeDirectory;
          TimeoutStopSec = 90;
          # Upstream reserves 78 for a data directory already owned by a server.
          RestartPreventExitStatus = [ 78 ];
          UMask = "0077";
        };
      };
    })
    (lib.mkIf (enabled && isDarwin) {
      launchd.agents.t3code = lib.mkIf cfg.server.enable {
        config = {
          Label = "com.t3tools.t3code.service";
          ProgramArguments = lib.mkForce (
            if cfg.server.environmentFile == null then command else [ (lib.getExe launchdWrapper) ]
          );
          EnvironmentVariables = environment;
          WorkingDirectory = homeDirectory;
          ThrottleInterval = 5;
          ExitTimeOut = 90;
          ProcessType = lib.mkForce "Interactive";
          Umask = 63;
          StandardOutPath = "${homeDirectory}/Library/Logs/t3code-server.log";
          StandardErrorPath = "${homeDirectory}/Library/Logs/t3code-server.log";
        };
      };
    })
  ];
}
