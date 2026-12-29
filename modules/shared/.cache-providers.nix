# Signed binary caches that this repository has reviewed. flake.nix must repeat
# these literally in nixConfig.
{
  nix-community = {
    url = "https://nix-community.cachix.org";
    key = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
  };
  cuda = {
    url = "https://cache.nixos-cuda.org";
    key = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=";
  };
  raspberry-pi = {
    url = "https://nixos-raspberrypi.cachix.org";
    key = "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI=";
  };
}
