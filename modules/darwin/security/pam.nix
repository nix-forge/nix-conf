{ lib, ... }: {
  # Keep Apple's protection that disables biometric authorization while the
  # screen is being recorded or remotely observed.
  system.defaults.CustomUserPreferences."com.apple.security.authorization".ignoreArd =
    lib.mkDefault false;

  security.pam.services = {
    sudo_local = {
      enable = lib.mkDefault true;

      # Use Apple's native Touch ID module. Password remains the fallback.
      touchIdAuth = lib.mkDefault true;
      watchIdAuth = lib.mkDefault false;
      reattach = lib.mkDefault false;
    };
  };
}
