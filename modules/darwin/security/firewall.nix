{ config, lib, ... }:
let
  cfg = config.networking.applicationFirewall;
in
{
  options.networking.applicationFirewall.blockedApplications = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "/usr/bin/python3" ];
    description = ''
      Executables whose incoming connections the application firewall blocks.
      Missing paths are skipped. Removing an entry does not unblock it.
    '';
  };

  config = {
    networking.applicationFirewall = {
      enable = lib.mkDefault true;
      blockAllIncoming = lib.mkDefault false;

      allowSignedApp = lib.mkDefault false;
      allowSigned = lib.mkDefault true;

      enableStealthMode = lib.mkDefault true;
    };

    system.activationScripts.postActivation.text = lib.mkIf (cfg.blockedApplications != [ ]) (
      lib.mkAfter ''
        for app in ${lib.escapeShellArgs cfg.blockedApplications}; do
          if [ -e "$app" ]; then
            /usr/libexec/ApplicationFirewall/socketfilterfw --blockapp "$app" >/dev/null 2>&1 || true
          fi
        done
      ''
    );
  };
}
