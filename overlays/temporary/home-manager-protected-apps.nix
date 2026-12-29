{ lib, ... }: {
  reason = "copyApps copies into running signed bundles and refreshes their timestamps in place, and cannot exclude independently transacted applications.";
  upstream = "https://github.com/nix-community/home-manager/blob/master/modules/targets/darwin/copyapps.nix";
  removal = "Home Manager supports exclusions for applications managed by a verified, running-app-aware transaction.";
  reviewedSources = {
    "modules/targets/darwin/copyapps.nix" =
      "cae56c0b5b0a88f9ffd39160e19d8f11bd3a53e57803d61fa089bceba7fe7c67";
  };
  inputPath = [ "home-manager" ];
  apply =
    upstream:
    let
      original = upstream + "/modules/targets/darwin/copyapps.nix";
      source = builtins.readFile original;
      # The bundles this configuration installs itself, as rsync and find
      # patterns below the target folder. Neither step may touch them.
      excluded = "(lib.optionals config.macos.applications.enable (lib.optional config.macos.applications.manageAll \"*.app\" ++ config.macos.applications.protectedBundles))";
      copyFlags = "              rsyncFlags=(\n                --recursive\n";
      refresh = "              run find \"$targetFolder\" \\\n";
      once = needle: lib.length (lib.splitString needle source) == 2;
      patched = builtins.toFile "copyapps-protected.nix" (
        if !(once copyFlags && once refresh) then
          throw "Review Home Manager copyApps before applying protected exclusions"
        else
          builtins.replaceStrings
            [ copyFlags refresh ]
            [
              (
                copyFlags
                + "                "
                + ''
                  ''${lib.concatMapStringsSep "\n                " (bundle: "--exclude=" + lib.escapeShellArg ("/" + bundle)) ${excluded}}
                ''
              )
              (
                refresh
                + "                "
                + ''
                  ''${lib.optionalString (${excluded} != [ ]) (
                    "\\( "
                    + lib.concatMapStringsSep " -o " (bundle: "-path \"$targetFolder\"/" + lib.escapeShellArg bundle) ${excluded}
                    + " \\) ! -path \"$targetFolder/*/*\" -prune -o"
                  )} \
                ''
              )
            ]
            source
      );
    in
    {
      disabledModules = [ original ];
      imports = [ patched ];
    };
}
