{
  render = { colors }: {
    dark = {
      # Controls use the macOS system blue and red with white labels, whatever
      # the base16 scheme picks for its own.
      mPrimary = "#0091ff";
      mOnPrimary = "#ffffff";
      mSecondary = colors.base0C;
      mOnSecondary = colors.base00;
      mTertiary = colors.base0E;
      mOnTertiary = colors.base00;
      mError = "#ff4245";
      mOnError = "#ffffff";
      mSurface = colors.base00;
      mOnSurface = colors.base05;
      mSurfaceVariant = colors.base01;
      # Lighter than base04, which falls below 3:1 on glass over a bright window.
      mOnSurfaceVariant = "#c8c8cc";
      mOutline = colors.base03;
      mShadow = colors.base00;
      mHover = colors.base02;
      mOnHover = colors.base06;
      terminal = {
        background = colors.base00;
        foreground = colors.base05;
        cursor = colors.base05;
        cursorText = colors.base00;
        selectionBg = colors.base02;
        selectionFg = colors.base06;
        normal = {
          black = colors.base00;
          red = colors.base08;
          green = colors.base0B;
          yellow = colors.base0A;
          blue = colors.base0D;
          magenta = colors.base0E;
          cyan = colors.base0C;
          white = colors.base05;
        };
        bright = {
          black = colors.base03;
          red = colors.base08;
          green = colors.base0B;
          yellow = colors.base0A;
          blue = colors.base0D;
          magenta = colors.base0E;
          cyan = colors.base0C;
          white = colors.base06;
        };
      };
    };
  };
}
