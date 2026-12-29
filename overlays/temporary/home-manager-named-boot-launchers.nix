{ lib, ... }: {
  reason = "Home Manager's named launchers require the Nix store to be available before launchd starts them.";
  upstream = "https://github.com/nix-community/home-manager/blob/2bceff1495c3d01fd16f646361c7916b4c1a577c/modules/launchd/default.nix";
  removal = "Home Manager supports naming a launcher that is available before an encrypted Nix store is mounted.";
  reviewedSources = {
    "modules/launchd/default.nix" = "4500673fae4868d81fa92d5694713d4aca69d4b74bdecb0564cd0d66812a2ed0";
    "modules/launchd/launchd.nix" = "6e01a206267b054d0355883c62673059615f459364ce1fa52c800c9b160a06e6";
  };
  inputPath = [ "home-manager" ];
  apply =
    upstream:
    let
      directory = upstream + "/modules/launchd";
      original = directory + "/default.nix";
      replaceOnce =
        needle: replacement: source:
        if lib.length (lib.splitString needle source) == 2 then
          builtins.replaceStrings [ needle ] [ replacement ] source
        else
          throw "Review Home Manager's launchd module before applying the named boot launcher option.";
      patched = lib.pipe (builtins.readFile original) [
        (replaceOnce "(import ./launchd.nix)" "launchdPlistOptions")
        (replaceOnce "        launcher = {\n" ''
          launcher = {
            bootPath = lib.mkOption {
              type = lib.types.nullOr (lib.types.strMatching "/.+");
              default = null;
              description = "Absolute path to a POSIX shell launcher present before the Nix store is mounted, used when waitForNixStore is enabled.";
            };
        '')
        (replaceOnce "            \"/bin/sh\"\n            \"-c\"" "            (if v.launcher.bootPath == null then \"/bin/sh\" else v.launcher.bootPath)\n            \"-c\"")
      ];
      module = builtins.toFile "home-manager-named-boot-launchers.nix" (
        "launchdPlistOptions: " + patched
      );
    in
    {
      disabledModules = [ original ];
      imports = [ (import module (import (directory + "/launchd.nix"))) ];
    };
}
