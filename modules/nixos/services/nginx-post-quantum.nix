{ config, lib, ... }:
let
  inherit (config.system.packageBuild) pkgs;
in
{
  imports = [ ../system/package-build-platform.nix ];

  # Ask Let's Encrypt for its ECDSA chain so clients with ISRG Root X2 can
  # validate the certificate without an RSA cross-signature.
  security.acme.defaults = {
    keyType = lib.mkDefault "ec384";
    extraLegoFlags = [
      "--preferred-chain"
      "ISRG Root X2"
    ];
  };

  services.nginx = {
    # The hybrid groups below need OpenSSL 3.5 or later.
    package = pkgs.nginx.override { openssl = pkgs.openssl_4_1; };
    appendHttpConfig = lib.mkAfter ''
      ssl_conf_command Groups "SecP384r1MLKEM1024:SecP256r1MLKEM768:X25519MLKEM768:P-384:P-256";
    '';
  };
}
