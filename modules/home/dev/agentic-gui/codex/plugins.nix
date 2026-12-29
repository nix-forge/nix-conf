{ config, lib, ... }:
let
  plugin = config.programs.chatgpt.securityProfilePlugin;
in
{
  imports = [ ./settings.nix ];

  options.programs.chatgpt.securityProfilePlugin = lib.mkOption {
    type = lib.types.nullOr lib.types.nonEmptyStr;
    default = null;
    example = "codex-security@openai-curated-remote";
    description = ''
      Plugin kept disabled in ordinary sessions and enabled only by the
      session-scoped `codex --profile security` layer.
    '';
  };

  config = lib.mkIf (plugin != null) {
    programs.chatgpt.settings.plugins.${plugin}.enabled = false;
    programs.codex.profiles.security = lib.mkIf config.programs.codex.enable {
      plugins.${plugin}.enabled = true;
    };
  };
}
