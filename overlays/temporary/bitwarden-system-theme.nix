_: {
  reason = "Bitwarden hides its process from /proc before Chromium has read the system theme, so the desktop portal refuses the request and the app starts light on a dark desktop.";
  upstream = "https://github.com/bitwarden/clients/blob/desktop-v2026.11.1/apps/desktop/src/main/window.main.ts";
  removal = "Unmodified Bitwarden starts dark on a Linux desktop whose portal reports a preference for dark.";
  reviewedSources."pkgs/by-name/bi/bitwarden-desktop" =
    "7e31514758cae4ac026a0e14684801b8f39d011b6148db2f7dc00c51bf95339f";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/bitwarden-system-theme.patch ];
    });
}
