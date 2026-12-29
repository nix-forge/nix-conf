let
  settings = lib: {
    eval-cores = lib.mkDefault 0;
    lazy-trees = true;
  };

  # The repaired Determinate build. A package set with this flake's overlays
  # already carries it as `nix`; other consumers need it built here, or the
  # assignment below would silently select stock Nix.
  determinateNix =
    inputs: pkgs:
    if pkgs.nixconfModulePackages or false then
      pkgs.nix
    else
      (import ../../overlays/permanent/determinate.nix { inherit inputs; } pkgs pkgs).nix;
in
{
  nixos =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.determinate.nixosModules.default ];
      options.nix.determinateNixdSettings = lib.mkOption {
        inherit ((pkgs.formats.json { })) type;
        default = { };
        description = "Host additions to Determinate Nixd configuration; one collector must own reclamation.";
      };
      config = {
        determinate.enable = true;
        nix = {
          settings = settings lib;
          package = lib.mkForce (determinateNix inputs pkgs);
        };
        environment.etc."determinate/config.json".text = builtins.toJSON (
          lib.recursiveUpdate { garbageCollector.strategy = "automatic"; } config.nix.determinateNixdSettings
        );
      };
    };

  darwin =
    {
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isAarch64;
    in
    {
      imports = [ inputs.determinate.darwinModules.default ];

      assertions = [
        {
          assertion = isAarch64;
          message = "Determinate Nix on Darwin only supports aarch64 (Apple Silicon)";
        }
      ];

      determinateNix = {
        enable = true;

        determinateNixd = {
          builder.state = "enabled";
          garbageCollector.strategy = "automatic";
        };

        customSettings = settings lib;
      };

      # Determinate Nixd owns the Nix daemon and its socket on Darwin.  The
      # legacy multi-user installer plist is unmanaged once `nix.enable` is
      # disabled, so nix-darwin intentionally preserves it.  Remove that
      # redundant daemon after its activation step has completed.
      system.activationScripts.postActivation.text = lib.mkAfter ''
        # shellcheck shell=bash
        legacyNixDaemonPlist=/Library/LaunchDaemons/org.nixos.nix-daemon.plist
        determinateNixDaemonPlist=/Library/LaunchDaemons/systems.determinate.nix-daemon.plist

        if [ -e "$legacyNixDaemonPlist" ] && [ -e "$determinateNixDaemonPlist" ]; then
          launchctl bootout system/org.nixos.nix-daemon 2>/dev/null || true
          rm -f "$legacyNixDaemonPlist"
        fi
      '';

    };

  homeManager =
    {
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isDarwin isAarch64;
    in
    {
      assertions = [
        {
          assertion = (!isDarwin) || isAarch64;
          message = "Determinate Nix on Darwin only supports aarch64 (Apple Silicon)";
        }
      ];

      imports = [ inputs.determinate.homeManagerModules.default ];

      # Determinate owns Darwin's Nix configuration and leaves HM's package
      # null. Do not ask Home Manager to generate a second nix.conf without
      # a corresponding package; the host's customSettings remain authoritative.
      nix = {
        enable = lib.mkIf isDarwin false;
        # Determinate's null conflicts with the host's Nix, which Home Manager
        # assigns to an attached home at the same priority.
        package = lib.mkForce null;
      };
    };
}
