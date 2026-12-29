{
  config,
  lib,
  pkgs,
  ...
}:
{
  # T3 runs some agents with OOMPolicy=stop, which ends the whole session when
  # the kernel kills any one command in it. Keep the session and report that
  # command's failure instead. Drop-ins override the transient scope property,
  # and T3 reads the effective value before stopping a scope.
  xdg.configFile."systemd/user/t3code-.scope.d/50-oom-policy.conf".text = ''
    [Scope]
    OOMPolicy=continue
  '';

  programs.t3code.package = lib.mkIf config.keyboard.macosShortcuts.enable pkgs.t3code-command-editing;
  programs.t3code.userSettings.providerInstances = {
    antigravity = {
      driver = "antigravity";
      enabled = true;
      config.binaryPath = lib.getExe pkgs.antigravity-cli;
    };
    opencode.enabled = true;
  };
}
