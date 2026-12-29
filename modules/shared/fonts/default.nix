let
  catalog = import ./packages.nix { };
  renderFontconfig = (import ./fontconfig.nix).render;
  selected =
    {
      config,
      pkgs,
      self,
      system,
      ...
    }:
    let
      personal = self.packages.${system};
    in
    catalog.select pkgs personal config.typography;
in
{
  nixos =
    {
      config,
      lib,
      myLib,
      pkgs,
      self,
      system,
      ...
    }:
    let
      fontPackages = selected {
        inherit
          config
          pkgs
          self
          system
          ;
      };
      rendered = renderFontconfig {
        inherit myLib pkgs fontPackages;
        fonts = config.stylix.fonts or (catalog.roles pkgs);
      };
    in
    {
      imports = [ ./options.nix ];
      fonts.fontconfig.enable = true;
      fonts.fontconfig.confPackages = lib.mkAfter [ rendered.package ];
      fonts.packages = fontPackages;
    };
  darwin =
    {
      config,
      lib,
      self,
      system,
      ...
    }:
    {
      imports = [ ./options.nix ];
      # Native user fonts are owned by Home Manager. Only document fonts shared
      # across accounts are copied into /Library/Fonts/Nix Fonts.
      fonts.packages = lib.optionals config.typography.restrictedFonts.enable (
        catalog.appleDocumentFonts self.packages.${system}
      );
    };
  homeManager =
    {
      config,
      inputs,
      lib,
      myLib,
      pkgs,
      self,
      system,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isLinux;
      fontPackages = selected {
        inherit
          config
          pkgs
          self
          system
          ;
      };
      fixes = import ../../../overlays/temporary { inherit inputs lib; };
      fontDirectories = map toString fontPackages;
    in
    {
      imports = [ ./options.nix ];
      # HM copies Darwin fonts from the profile. On Linux, Fontconfig reads each
      # package by its store path instead: applications that bundle Fontconfig,
      # such as Chrome, rescan every font when its path changes, and the path of
      # the profile changes with every generation. NixOS lists fonts the same way.
      home.packages = lib.optionals (!isLinux) fontPackages;
      fonts.fontconfig = lib.mkIf isLinux (
        let
          rendered = renderFontconfig {
            inherit myLib pkgs fontPackages;
            fonts = config.stylix.fonts or (catalog.roles pkgs);
          };
        in
        {
          enable = lib.mkDefault true;
          configFile."css-generic-alias" = {
            enable = true;
            priority = 49;
            source = rendered.cssGenericAlias;
          };
          configFile."private-use-fallback" = {
            enable = true;
            priority = 50;
            source = rendered.privateUseFallback;
          };
          configFile."font-packages" = {
            enable = true;
            priority = 10;
            settings = {
              description = "Add the selected font packages";
              dir = fontDirectories;
              cachedir = toString (pkgs.makeFontsCache { inherit fontDirectories; });
            };
          };
          # After the default fonts, whose families it reorders.
          configFile."cjk-language" = {
            enable = true;
            priority = 53;
            source = rendered.cjkLanguage;
          };
          # HM lists the same fonts by their immutable path as well.
          configFile."profile-fonts" = lib.mkIf config.submoduleSupport.externalPackageInstall (
            fixes.apply "home-manager-profile-font-cache" {
              enable = true;
              priority = 53;
              settings = {
                description = "Ignore fonts found through the mutable profile path";
                selectfont.rejectfont.glob = "${config.home.profileDirectory}/share/fonts/*";
              };
            }
          );
        }
      );
    };
}
