_: {
  reason = "A Mac's case-insensitive Nix store can rename the ncurses directory `l` because `L` exists, which breaks the initrd's terminal entry in images built there.";
  upstream = "https://github.com/NixOS/nixpkgs/blob/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6/nixos/modules/config/terminfo.nix";
  removal = "The initrd module no longer reads terminal entries by their literal store path, or the Pi is no longer built from a Mac.";
  reviewedSources = {
    "nixos/modules/config/terminfo.nix" =
      "6f7b9e83b71ccd34071e1b71215edb521483bb1db1ee42b6dd38c8cadc8e9a96";
  };
  inputPath = [ "nixpkgs" ];
}
