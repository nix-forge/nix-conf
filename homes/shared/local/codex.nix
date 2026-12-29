{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  disabledPlugins = [
    "presentations@openai-primary-runtime"
    "template-creator@openai-primary-runtime"
    "data-analytics@openai-curated-remote"
    "pages@openai-curated-remote"
    "sites@openai-curated-remote"
    "openai-templates@openai-curated-remote"
    "work-pets@openai-curated-remote"
  ];
  disabledApps = [
    "asdk_app_6a83901dde988191b3f3cefdcc19acfa"
    "asdk_app_69a089a326dc8191b32a3f2553f5be2c"
    "connector_openai_pages"
    "connector_20205bf7d4e99a89d7154bb849718324"
    "connector_1p_4a72ddeef4c481918f92d8e8df18fb2c"
    "connector_1p_689987207de08191979cf68eca2941c6"
  ];
in
{
  programs.chatgpt = {
    securityProfilePlugin = "codex-security@openai-curated-remote";
    settings = {
      plugins =
        lib.genAttrs disabledPlugins (_: {
          enabled = false;
        })
        // lib.optionalAttrs isLinux {
          "unified-computer-use@openai-bundled".enabled = false;
          "codex-app-tools@openai-bundled".enabled = false;
        };
      apps = lib.genAttrs disabledApps (_: {
        enabled = false;
      });
      features = lib.optionalAttrs isLinux { computer_use = false; };
    };
  };
}
