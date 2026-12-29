{
  config,
  lib,
  pkgs,
  ...
}:
let
  placeholders = config.nixSeal.placeholder;
  signingKey = lib.removeSuffix "\n" (
    builtins.readFile config.site.keys.macbook.gitSigningHistorical
  );
in
{
  imports = [ ../../../hosts/shared/local/secrets-owner.nix ];

  programs.huggingface-cli.tokenFile = config.nixSeal.secrets.hf-token.path;

  # Give the browser's import picker a stable JSON filename. Link to the
  # current sealed generation instead of copying plaintext into another file.
  # User tmpfiles recreates the link at login and Home Manager activation.
  systemd.user.tmpfiles.rules = lib.mkIf pkgs.stdenv.hostPlatform.isLinux [
    "L+ %t/refined-github-token-import.json - - - - ${
      lib.strings.escapeC [
        "\\"
        " "
        "\n"
        "\r"
        "\t"
      ] config.nixSeal.templates.refined-github-token-import.path
    }"
  ];

  nixSeal = {
    secrets = {
      cornell-net-id = { };
      git-privacy-policy = { };
      git-user-name = { };
      git-user-email = { };
      git-user-email-cornell = { };
      git-user-email-github = { };
      hf-token.description = "Hugging Face, Settings, Access Tokens";
      refined-github-token.description = "GitHub, Settings, Developer settings";
      nix-token-github-com.description = "GitHub, Settings, Developer settings; no scopes";
    };
    templates = lib.mapAttrs (_: content: { inherit content; }) {
      cornell-net-id-ssh-config = ''
        User ${placeholders.cornell-net-id}
      '';
      gitconfig-username = ''
        [user]
            name = "${placeholders.git-user-name}"
      '';
      gitconfig-useremail = ''
        [user]
            email = "${placeholders.git-user-email}"
      '';
      gitconfig-useremail-cornell = ''
        [user]
            email = "${placeholders.git-user-email-cornell}"
      '';
      gitconfig-useremail-github = ''
        [user]
            email = "${placeholders.git-user-email-github}"
      '';
      nix-access-tokens = ''
        access-tokens = github.com=${placeholders.nix-token-github-com}
      '';
      # Use the dedicated Refined GitHub credential through its supported
      # Import UI. Keep the rendered token out of browser policies.
      # GitHub token values contain only JSON-safe letters, digits and underscores.
      refined-github-token-import = builtins.toJSON {
        __webextOptionsSync = "Refined GitHub";
        personalToken = [ placeholders.refined-github-token ];
      };
      git-allowedsigners = ''
        ${placeholders.git-user-email} namespaces="git" ${signingKey}
        ${placeholders.git-user-email-github} namespaces="git" ${signingKey}
        ${placeholders.git-user-email-cornell} namespaces="git" ${signingKey}
      '';
    };
  };
}
