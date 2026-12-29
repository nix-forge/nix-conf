{ lib, ... }: {
  reason = "Activation resets App Management consent automatically instead of failing for a native user decision, and the boot job, which never updates apps, aborts on the same check before it sets up /etc and the keyboard.";
  upstream = "https://github.com/nix-darwin/nix-darwin/blob/bb0b90dbd54e207100de72b5dcbe3188c98a4b69/modules/system/applications.nix";
  removal = "Upstream App Management checks retain permission failures without resetting TCC, report the required native consent, and do not run in the activate-system launchd job.";
  reviewedSources = {
    "modules/system/applications.nix" =
      "5fa32b7c8cae77aa06a287dee376baa4dde0aaaadf7dc1b59cace788a982694d";
  };
  inputPath = [ "nix-darwin" ];
  apply =
    upstream:
    let
      original = upstream + "/modules/system/applications.nix";
      source = builtins.readFile original;
      resetBlock = "          # The TCC service required to modify notarised app bundles is `kTCCServiceSystemPolicyAppBundles`\n          # and we can reset it to ensure the user gets another prompt\n          tccutil reset SystemPolicyAppBundles > /dev/null\n";
      consentMessage = "            printf >&2 '`darwin-rebuild` requires permission to update your apps, please accept the notification\\n'\n            printf >&2 'and grant the permission for your terminal emulator in System Settings.\\n'\n";
      # launchd sets XPC_SERVICE_NAME to the label of the job. The boot job runs
      # the same checks without App Management consent and copies no apps.
      checkGuard = "      if ! ensureAppManagement; then\n        if [[ \"$(launchctl managername)\" != Aqua ]]; then\n";
      patched = builtins.toFile "darwin-app-management-consent.nix" (
        if builtins.length (lib.splitString resetBlock source) != 2 then
          throw "Expected exactly one upstream automatic TCC reset block"
        else if builtins.length (lib.splitString consentMessage source) != 2 then
          throw "Expected exactly one upstream App Management consent message"
        else if builtins.length (lib.splitString checkGuard source) != 2 then
          throw "Expected exactly one upstream App Management check"
        else
          builtins.replaceStrings
            [ checkGuard resetBlock consentMessage ]
            [
              "      if [[ \"''\${XPC_SERVICE_NAME-}\" != \"\${config.launchd.labelPrefix}.activate-system\" ]] && ! ensureAppManagement; then\n        if [[ \"$(launchctl managername)\" != Aqua ]]; then\n"
              "          # App Management consent is user-owned; activation never resets TCC.\n"
              "            printf >&2 '`darwin-rebuild` could not update your apps; App Management permissions were left unchanged.\\n'\n            printf >&2 'In System Settings > Privacy & Security > App Management, grant access to the terminal running this command, then rerun it.\\n'\n"
            ]
            source
      );
    in
    {
      disabledModules = [ original ];
      imports = [ patched ];
    };
}
