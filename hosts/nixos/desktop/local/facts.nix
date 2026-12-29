# Facts of this machine which its attached home reads through `osConfig`,
# so that the home does not depend on the layout of this host's files.
{ lib, ... }:
let
  inherit (import ./storage/.storage-roles.nix) workMount;
  keyboard = import ./hardware/wooting/.device.nix;
  fact =
    description: value:
    lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = value;
      inherit description;
    };
in
{
  options.site.host = {
    workMount = fact "Mount point of the development volume." workMount;
    workKeyboard = fact "Kernel names of the work keyboard and of its devices to ignore." keyboard.input;
  };
}
