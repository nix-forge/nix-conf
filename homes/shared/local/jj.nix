{ config, lib, ... }:
let
  templatedIdentity =
    builtins.hasAttr "git-user-name" config.nixSeal.secrets
    && builtins.hasAttr "git-user-email-github" config.nixSeal.secrets;
  gitSsh = config.programs.git.settings.gpg.ssh;
in
{
  programs.jujutsu.settings = {
    signing = {
      behavior = "drop";
      backend = "ssh";
      inherit (config.programs.git.signing) key;
      backends.ssh = {
        inherit (gitSsh) program;
        allowed-signers = gitSsh.allowedSignersFile;
      };
    };

    # Batch interactive SSH signatures when a change is pushed instead of
    # prompting on every amend or rebase.
    git.sign-on-push = true;
  };

  nixSeal.templates = lib.optionalAttrs templatedIdentity {
    jujutsu-identity = {
      content = ''
        [user]
        name = "${config.nixSeal.placeholder.git-user-name}"
        email = "${config.nixSeal.placeholder.git-user-email-github}"
      '';
    };
  };

  # Link to the template instead of reading it here: at boot, activation runs
  # before nix-seal can deliver anything to the user's session.
  xdg.configFile = lib.optionalAttrs templatedIdentity {
    "jj/conf.d/90-local-identity.toml".source =
      config.lib.file.mkOutOfStoreSymlink config.nixSeal.templates.jujutsu-identity.path;
  };
  programs.jujutsu.runtimeIdentity.enable = !templatedIdentity;
}
