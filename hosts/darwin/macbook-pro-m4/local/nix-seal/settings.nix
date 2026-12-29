{
  imports = [ ../../../../shared/local/nix-seal.nix ];
  # Grant the financial vault key to this target only.
  nixSeal.secrets.homelab-actual-vault-key = { };
}
