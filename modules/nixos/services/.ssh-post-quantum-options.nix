# Interface shared by the NixOS and nix-darwin ML-DSA SSH services.
lib:
let
  inherit (lib) mkEnableOption mkOption types;
in
{
  enable = mkEnableOption "SSH requiring ML-DSA-87 for server and user authentication";
  port = mkOption {
    type = types.nullOr types.port;
    default = null;
    description = "TCP listener port for ML-DSA SSH, required when enabled. The host owns its ingress rules.";
  };
  addressFamily = mkOption {
    type = types.enum [
      "any"
      "inet"
      "inet6"
    ];
    default = "inet";
    description = "Address family the ML-DSA listener accepts, as in sshd_config(5).";
  };
  authorizedKeys = mkOption {
    type = types.attrsOf (types.nonEmptyListOf types.singleLineStr);
    default = { };
    description = "Authorized ML-DSA public key lines by local account.";
  };
}
