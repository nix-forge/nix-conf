# Catalog only: package construction and repairs belong to nixpkgs-personal.
_:
let
  catalog = {
    compatibility = {
      # These are external CSS/platform protocol identifiers, not desktop
      # roles. Keep them in one catalog so templates and tests do not copy
      # compatibility names independently.
      appleSystemFamily = "-apple-system";
      blinkMacSystemFamily = "BlinkMacSystemFont";
      appleColorEmojiFamily = "Apple Color Emoji";
      appleSansPrefix = "SF ";
      appleSerifPrefix = "New York";
      appleHelveticaNeueFamily = "Helvetica Neue";
      privateUseFallbackFamily = "Lucida Grande";
    };
    roles = pkgs: {
      monospace = {
        package = pkgs.nerd-fonts.monaspace;
        name = "MonaspiceNe Nerd Font";
      };
      sansSerif = {
        package = pkgs.inter;
        name = "Inter";
      };
      serif = {
        package = pkgs.literata;
        name = "Literata";
      };
      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };
    # Han characters share code points but differ in shape between regions. The
    # fallbacks below start with Simplified Chinese; text tagged with another
    # language prefers its own region. `contains` also accepts a country, as in
    # "ja-jp", but would let a plain "zh" match every Chinese region.
    cjk = {
      styles = [
        "Sans"
        "Serif"
        "Sans Mono"
      ];
      defaultRegion = "SC";
      languages = [
        {
          lang = "ja";
          compare = "contains";
          region = "JP";
        }
        {
          lang = "ko";
          compare = "contains";
          region = "KR";
        }
        {
          lang = "zh-tw";
          compare = "eq";
          region = "TC";
        }
        {
          lang = "zh-hant";
          compare = "eq";
          region = "TC";
        }
        {
          lang = "zh-hk";
          compare = "eq";
          region = "HK";
        }
        {
          lang = "zh-mo";
          compare = "eq";
          region = "HK";
        }
      ];
    };
    fallbacks =
      fonts:
      let
        cjkFamilies =
          style:
          map (region: "Noto ${style} CJK ${region}") [
            "SC"
            "TC"
            "HK"
            "JP"
            "KR"
          ];
        # Widely used scripts that the role fonts do not cover. Without them the
        # choice depends on which of the installed fonts sorts first.
        scripts =
          style:
          map (script: "Noto ${style} ${script}") [
            "Hebrew"
            "Devanagari"
            "Bengali"
            "Tamil"
            "Thai"
          ];
        # After emoji, which stay in color.
        symbols = [
          "Noto Sans Symbols"
          "Noto Sans Symbols 2"
          "Noto Sans Math"
        ];
      in
      {
        serif = [
          fonts.serif.name
        ]
        ++ cjkFamilies "Serif"
        ++ [
          fonts.emoji.name
          "Noto Serif"
          "Noto Naskh Arabic"
        ]
        ++ scripts "Serif"
        ++ symbols;
        sansSerif = [
          fonts.sansSerif.name
        ]
        ++ cjkFamilies "Sans"
        ++ [
          fonts.emoji.name
          "Noto Sans"
          "Noto Sans Arabic"
        ]
        ++ scripts "Sans"
        ++ symbols;
        monospace = [
          fonts.monospace.name
        ]
        ++ cjkFamilies "Sans Mono"
        ++ [
          fonts.emoji.name
          "Noto Sans Mono"
          "DejaVu Sans Mono"
          "Noto Sans Arabic"
        ]
        ++ scripts "Sans"
        ++ symbols;
        emoji = [ fonts.emoji.name ];
      };

    appleDocumentFonts =
      packages: with packages.apple-fonts.assets; [
        apple-asset-brill-italic
        apple-asset-brill-roman
        apple-asset-canela-regular
        apple-asset-caneladeck-regular
        apple-asset-canelatext-regular
        apple-asset-domainedisplay-regular
        apple-asset-foundersgrotesk-regular
        apple-asset-foundersgroteskcond-reg
        apple-asset-foundersgrotesktext-regular
        apple-asset-graphik-regular
        apple-asset-graphikcompact-regular
        apple-asset-produkt-regular
        apple-asset-proximanova-regular
        apple-asset-publicoheadline-roman
        apple-asset-publicotext-roman
        apple-asset-spotmono-regular
      ];

    base =
      pkgs: personal: with pkgs; [
        material-design-icons
        font-awesome
        material-icons
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-cjk-serif
        noto-fonts-lgc-plus
        source-sans
        source-serif
        source-han-sans
        source-han-serif
        corefonts
        liberation_ttf
        dejavu_fonts
        open-sans
        freefont_ttf
        gyre-fonts
        unifont
        roboto
        b612
        work-sans
        inter
        lato
        lexend
        literata
        noto-fonts-color-emoji
        personal.twemoji-color-font-optional
        twitter-color-emoji
        openmoji-color
        (joypixels.override { acceptLicense = true; })
        nerd-fonts.fira-code
        nerd-fonts.jetbrains-mono
        nerd-fonts.caskaydia-cove
        nerd-fonts.monaspace
        ipafont
        ipaexfont
        hanazono
        kanji-stroke-order-font
        newcomputermodern
        cm_unicode
      ];
    design =
      pkgs: personal: choice:
      if choice == "full" then
        [
          # Includes STIX Two for mathematics.
          personal.google-fonts-design
          personal.mplus-outline-fonts-compatible
        ]
      else if choice == "curated" then
        [
          pkgs.mplus-outline-fonts.githubRelease
          pkgs.stix-two
          # A small collection for hosts that do not need the complete catalog.
          (pkgs.google-fonts.override { fonts = [ "Iosevka Charon Mono" ]; })
        ]
      else
        [
          pkgs.mplus-outline-fonts.githubRelease
          pkgs.stix-two
        ];
    optionalEmoji = _pkgs: personal: [
      personal.firefox-emoji
      personal.emojione-legacy
      personal.mutant-standard-emoji
    ];
    select =
      pkgs: personal: typography:
      pkgs.lib.unique (
        catalog.base pkgs personal
        ++ pkgs.lib.optionals typography.restrictedFonts.enable [ personal.ttf-ms-win11-auto ]
        ++ pkgs.lib.optionals (
          typography.restrictedFonts.enable
          && typography.optionalEmoji.enable
          && pkgs.stdenv.hostPlatform.isLinux
        ) [ personal.apple-color-emoji ]
        ++ catalog.design pkgs personal typography.designLibrary
        ++ pkgs.lib.optionals typography.optionalEmoji.enable (catalog.optionalEmoji pkgs personal)
      );
  };
in
catalog
