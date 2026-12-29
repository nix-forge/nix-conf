{ config, lib, ... }:
let
  primaryUser = config.system.primaryUser;
  home = if primaryUser == null then { } else config.home-manager.users.${primaryUser} or { };
  applications = home.macos.applications or { };
  enabled =
    (applications.enable or false)
    && ((applications.manageAll or false) || (applications.protectedBundles or [ ]) != [ ]);
  lifecycle = lib.getExe applications.lifecyclePackage;
  user = lib.escapeShellArg primaryUser;
in
lib.mkIf enabled {
  # Root and user Launch Services maintain separate registries. Reconcile
  # the system registry after Home Manager has installed the applications.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    ${lifecycle} --mode refresh-system || exit 1
  '';

  # User status wakes the helper. It independently verifies live identities.
  launchd.daemons.macos-application-registry = {
    # `command` waits for the Nix store, which is not mounted yet at boot.
    command = "${lifecycle} --mode refresh-system --if-changed";
    serviceConfig = {
      WatchPaths = [ "${home.xdg.stateHome}/macos-applications/lifecycle" ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 30;
      StandardOutPath = "/var/log/macos-application-registry.log";
      StandardErrorPath = "/var/log/macos-application-registry-errors.log";
    };
  };

  # Running applications must be checked before any other preparation step,
  # independently of where this module lands in the import order.
  system.activationScripts.preActivation.text = lib.mkOrder 400 ''
    /bin/launchctl asuser "$(/usr/bin/id -u ${user})" \
      /usr/bin/sudo --user=${user} -- ${lifecycle} --mode preflight || exit 1
  '';
}
