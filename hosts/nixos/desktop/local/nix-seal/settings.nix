_: {
  imports = [ ../../../../shared/local/nix-seal.nix ];

  # Authentication is also available with a free account; this does not
  # enable a paid cache or a subscription.
  services.flakehubLogin.credentialUnits = [ "nix-seal.service" ];
  nixSeal.secrets.flakehub-password.restartUnits = [ "flakehub-login.service" ];
}
