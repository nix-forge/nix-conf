# These declarations expose missing credentials through nix-seal's bootstrap
# plan. Values are created and sealed on the administrator host, never here.
# A changed secret restarts only the running units listed in restartUnits, so
# list every long-running reader. Units that require a listed unit follow it.
_: {
  nixSeal.secrets = {
    homelab-sonarr-username = {
      restartUnits = [ "homelab-web-auth-sonarr.service" ];
    };
    homelab-sonarr-password = {
      restartUnits = [ "homelab-web-auth-sonarr.service" ];
    };
    homelab-radarr-username = {
      restartUnits = [ "homelab-web-auth-radarr.service" ];
    };
    homelab-radarr-password = {
      restartUnits = [ "homelab-web-auth-radarr.service" ];
    };
    homelab-lidarr-username = {
      restartUnits = [ "homelab-web-auth-lidarr.service" ];
    };
    homelab-lidarr-password = {
      restartUnits = [ "homelab-web-auth-lidarr.service" ];
    };
    homelab-prowlarr-username = {
      restartUnits = [ "homelab-web-auth-prowlarr.service" ];
    };
    homelab-prowlarr-password = {
      restartUnits = [ "homelab-web-auth-prowlarr.service" ];
    };
    homelab-bazarr-username = {
      restartUnits = [ "homelab-web-auth-bazarr.service" ];
    };
    homelab-bazarr-password = {
      restartUnits = [ "homelab-web-auth-bazarr.service" ];
    };
    homelab-jellyfin-admin-username = {
      restartUnits = [
        "homelab-integrate-jellyfin.service"
        "homelab-integrate-seerr.service"
      ];
    };
    homelab-jellyfin-viewer-username = {
      restartUnits = [
        "homelab-integrate-jellyfin.service"
        "homelab-integrate-seerr.service"
      ];
    };
    homelab-seerr-admin-email = {
      restartUnits = [ "homelab-integrate-seerr.service" ];
    };
    homelab-indexer-proxy-username = {
      restartUnits = [
        "microsocks.service"
        "homelab-integrate-prowlarr.service"
      ];
    };
    homelab-navidrome-admin-username = {
      restartUnits = [ "music-discovery-bootstrap.service" ];
    };
    homelab-navidrome-service-username = {
      restartUnits = [ "music-discovery-bootstrap.service" ];
    };
    homelab-navidrome-listener-username = {
      restartUnits = [ "music-discovery-bootstrap.service" ];
    };
    homelab-aurral-admin-username = {
      restartUnits = [ "aurral-bootstrap.service" ];
    };
    homelab-aurral-admin-password = {
      restartUnits = [ "aurral-bootstrap.service" ];
    };
    homelab-qbittorrent-username = {
      restartUnits = [ "bookorbit-bootstrap.service" ];
    };
    homelab-qbittorrent-password = {
      restartUnits = [ "bookorbit-bootstrap.service" ];
    };
    homelab-qbittorrent-password-hash = {
      description = "PBKDF2 hash of homelab-qbittorrent-password, as qBittorrent stores it";
    };
    homelab-qbittorrent-api-key = {
      description = "API key from the qBittorrent Web UI, starts with qbt_";
      restartUnits = [ "qbittorrent.service" ];
    };
    homelab-sonarr-api-key = {
      description = "API key of Sonarr";
      generate = true;
      restartUnits = [
        "homelab-key-sonarr.service"
        "unpackerr.service"
      ];
    };
    homelab-radarr-api-key = {
      description = "API key of Radarr";
      generate = true;
      restartUnits = [
        "homelab-key-radarr.service"
        "unpackerr.service"
      ];
    };
    homelab-lidarr-api-key = {
      description = "API key of Lidarr";
      generate = true;
      restartUnits = [ "homelab-key-lidarr.service" ];
    };
    homelab-prowlarr-api-key = {
      description = "API key of Prowlarr";
      generate = true;
      restartUnits = [
        "homelab-key-prowlarr.service"
        "bookorbit-bootstrap.service"
      ];
    };
    homelab-prowlarr-indexers = { };
    homelab-indexer-proxy-password = {
      restartUnits = [
        "microsocks.service"
        "homelab-integrate-prowlarr.service"
      ];
    };
    homelab-bazarr-api-key = {
      description = "API key of Bazarr";
      generate = true;
      restartUnits = [ "bazarr.service" ];
    };
    homelab-subdl-api-key = {
      restartUnits = [ "homelab-integrate-bazarr.service" ];
    };
    homelab-jellyfin-admin-password = {
      restartUnits = [
        "homelab-integrate-jellyfin.service"
        "homelab-integrate-seerr.service"
      ];
    };
    homelab-jellyfin-viewer-password = {
      restartUnits = [
        "homelab-integrate-jellyfin.service"
        "homelab-integrate-seerr.service"
      ];
    };
    homelab-pocket-id-encryption-key = { };
    # Keycloak imports the realm and the bootstrap administrator only on its
    # first start, so a restart would not apply a change to either.
    homelab-identity-realm = { };
    homelab-identity-admin-env = {
      restartUnits = [ "homelab-actual-identity.service" ];
    };
    homelab-wardrowbe-env = {
      restartUnits = [
        "wardrowbe-backend.service"
        "wardrowbe-frontend.service"
        "wardrowbe-image-worker.service"
        "wardrowbe-worker.service"
      ];
    };
    homelab-miniflux-username = { };
    homelab-miniflux-password = { };
  };

  nixSeal.templates = {
    homelab-miniflux-admin-env = {
      content = ''
        ADMIN_USERNAME={{nix-seal:homelab-miniflux-username}}
        ADMIN_PASSWORD={{nix-seal:homelab-miniflux-password}}
      '';
      restartUnits = [ "miniflux.service" ];
    };
    homelab-qbittorrent-webui-ini = {
      content = ''
        [Preferences]
        WebUI\Username={{nix-seal:homelab-qbittorrent-username}}
        WebUI\Password_PBKDF2={{nix-seal:homelab-qbittorrent-password-hash}}
      '';
      restartUnits = [ "qbittorrent.service" ];
    };
    homelab-qbittorrent-login-json = {
      content = ''
        {"username":"{{nix-seal:homelab-qbittorrent-username}}","password":"{{nix-seal:homelab-qbittorrent-password}}"}
      '';
      restartUnits = [ "homelab-storage-pressure.service" ];
    };
  };

}
