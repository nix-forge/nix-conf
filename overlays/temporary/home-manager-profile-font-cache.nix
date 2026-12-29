_: {
  reason = "Fontconfig caches the per-user profile's font directory by path and modification time, which Nix fixes, so fonts from earlier generations keep matching after their files are gone. Chromium then skips Arial, Times New Roman and other families that are installed.";
  upstream = "https://github.com/nix-community/home-manager/blob/2bceff1495c3d01fd16f646361c7916b4c1a577c/modules/misc/fontconfig.nix";
  removal = "Neither Home Manager nor Fontconfig's XDG_DATA_DIRS lookup reads fonts through /etc/profiles, or Fontconfig detects that a profile with an unchanged timestamp points to another generation.";
  reviewedSources = {
    "modules/misc/fontconfig.nix" = "c6f488776f32822287772533ee8e4f9a70b064c448d108baee30f56af7322db0";
  };
  inputPath = [ "home-manager" ];
}
