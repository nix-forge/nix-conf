# nix-darwin declares `system.primaryUser` itself. NixOS has no equivalent, so
# declare it under the same name for host settings shared by both platforms.
{ lib, ... }: {
  options.system.primaryUser = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "alice";
    description = ''
      Login name of the person this machine belongs to. Host settings which
      grant that account access, or read its Home Manager profile, use this
      instead of a literal name.
    '';
  };
}
