{ config, lib, ... }:
let
  user = config.system.primaryUser;
in
{
  # macOS sudo keeps the caller's HOME. An app opened from a root shell with
  # `sudo -u <user> open` then looks for its Keychain in /var/root, which
  # breaks credential storage and Touch ID unlock until the app is relaunched.
  # Scope the override to commands run as the login user.
  security.sudo.extraConfig = lib.mkIf (user != null) ''
    Defaults>${user} always_set_home
  '';
}
