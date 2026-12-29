{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [
    bun
    nodejs

    oxlint
    oxfmt

    playwright-test
  ];

  # Existing macOS downloads use the XDG cache rather than ~/Library/Caches.
  home.sessionVariables = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    PLAYWRIGHT_BROWSERS_PATH = "${config.xdg.cacheHome}/ms-playwright";
  };
}
