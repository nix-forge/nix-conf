{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = lib.escapeShellArg config.system.primaryUser;
in
{
  # nix-darwin installs the vendor-signed Chrome bundle into the system
  # Applications directory, where a user-scope updater cannot replace it.
  environment.systemPackages = [ pkgs.google-chrome ];

  # The root-owned app requires administrator approval to install a system
  # updater. Keep the wake jobs disabled if any external updater was installed.
  system.activationScripts.extraActivation.text = ''
    chromeUpdaterUid="$(/usr/bin/id -u -- ${user})" || exit 1
    for chromeUpdaterJob in com.google.GoogleUpdater.wake com.google.keystone.agent com.google.keystone.xpcservice; do
      /bin/launchctl disable "user/$chromeUpdaterUid/$chromeUpdaterJob" || exit 1
    done
    /bin/launchctl disable system/com.google.GoogleUpdater.wake.system || exit 1
  '';
}
