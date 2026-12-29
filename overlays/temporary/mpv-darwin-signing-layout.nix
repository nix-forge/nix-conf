_: {
  reason = "The Darwin app includes empty source placeholders where codesign expects executable code.";
  upstream = "https://github.com/NixOS/nixpkgs/blob/04906337b6d53e8bb0eaf0470ae9f070a4d4eb55/pkgs/by-name/mp/mpv/package.nix";
  removal = "The selected mpv app omits the source placeholders and passes native strict signature verification.";
  reviewedSources = {
    "pkgs/by-name/mp/mpv-unwrapped" =
      "374777a0a58813599d99603159c0c16a74d97d1f07e94d8a8a9f548f4119b008";
    "pkgs/by-name/mp/mpv" = "2f5bb962c055280f4e105dd825976b2d39d661eefb73f42662da323ca6312f38";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      buildCommand = old.buildCommand + ''
        executables="$out/Applications/mpv.app/Contents/MacOS"
        for placeholder in "$executables/.gitkeep" "$executables/lib/.gitkeep"; do
          test -f "$placeholder"
          test ! -s "$placeholder"
          unlink "$placeholder"
        done
        rmdir "$executables/lib"
      '';
    });
}
