# `desktop.wallpaper`: static (Hyprpaper), rotating (awww) or video (mpvpaper)
# wallpapers. The dot-prefixed files beside this one are its private parts.
{
  config,
  lib,
  myLib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.desktop.wallpaper;
  hypr = import ../.hypr.nix { inherit config lib; };
  systemdUtils = import (pkgs.path + "/nixos/lib/utils.nix") {
    inherit lib pkgs;
    config = { };
  };
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  catalog = builtins.fromJSON (builtins.readFile ./wallpaper-catalog.json);

  commands = import ./.commands.nix {
    inherit
      config
      lib
      myLib
      pkgs
      ;
  };
  inherit (commands) control wallpaperPolicy;

  gallery = import ./.gallery.nix {
    inherit
      config
      lib
      myLib
      pkgs
      catalog
      control
      wallpaperPolicy
      ;
  };

  sources = import ./.sources.nix {
    inherit
      config
      lib
      myLib
      pkgs
      catalog
      wallpaperPolicy
      ;
  };
in
{
  options.desktop.wallpaper = import ./.options.nix {
    inherit config lib catalog;
    inherit (sources) connectionOptions;
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      (import ./.assertions.nix { inherit config lib isLinux; })

      {
        warnings = hypr.luaWarnings "desktop.wallpaper";

        xdg.configFile."desktop-wallpaper/policy-command".source = lib.getExe wallpaperPolicy;
        home.packages = [
          commands.wallpaperChooser
          commands.wallpaperImporter
          commands.wallpaperSettings
        ];
      }

      (lib.mkIf (cfg.mode == "static") (import ./.static.nix { inherit config lib pkgs; }))

      (lib.mkIf (cfg.mode == "rotate") (
        lib.mkMerge [
          gallery.config
          (import ./.hyprland.nix {
            inherit lib pkgs hypr;
            inherit (gallery) wallpaperPicker;
          })
          (import ./.rotation.nix {
            inherit
              config
              lib
              pkgs
              control
              systemdUtils
              ;
          })
          sources.config
          (lib.mkIf (cfg.loginPicture != null) (
            import ./.login.nix {
              inherit
                config
                lib
                myLib
                pkgs
                ;
            }
          ))
          (lib.mkIf (sources.fetcherUnits != [ ] && cfg.initialFetches > 0) (
            import ./.seed.nix {
              inherit
                config
                lib
                myLib
                pkgs
                ;
              inherit (sources) fetcherTimeoutMinutes fetcherUnits;
            }
          ))
        ]
      ))

      (lib.mkIf cfg.motion.enable (
        import ./.motion.nix {
          inherit
            lib
            myLib
            options
            pkgs
            control
            ;
        }
      ))

      (lib.mkIf (cfg.mode == "video") (
        import ./.video.nix {
          inherit
            config
            lib
            pkgs
            systemdUtils
            ;
        }
      ))
    ]
  );
}
