{ config, ... }: {
  imports = [ ./secrets-owner.nix ];

  services.flakehubLogin.tokenFile = config.nixSeal.secrets.flakehub-password.path;

  nixSeal = {
    secrets.flakehub-password.description = "FlakeHub, Settings, Tokens";
    secrets.nix-token-github-com.description = "GitHub, Settings, Developer settings; no scopes";
    templates.nix-access-tokens.content = ''
      access-tokens = github.com=${config.nixSeal.placeholder.nix-token-github-com}
    '';
  };
}
