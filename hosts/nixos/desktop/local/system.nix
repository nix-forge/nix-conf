{
  config,
  lib,
  pkgs,
  ...
}:
{
  nix.settings = {
    # This 30 GiB interactive desktop exhausted RAM during concurrent builds.
    # The shared auto/0 settings allow 16 builds, each using all 16 CPUs.
    # Two large builders also exceed the daemon's reclaim threshold.
    # Keep one derivation at a time, with twelve compiler jobs on 16 threads.
    # Memory limits and scheduling weights retain interactive headroom.
    max-jobs = 1;
    cores = 12;
    # A representative package evaluation took comparable time with four and
    # sixteen evaluator threads. Bound evaluation separately from builders so
    # it does not request all logical CPUs during interactive work.
    eval-cores = 8;
  };

  # Bound daemon builders separately from user-side Nix evaluations.
  systemd.services.nix-daemon.serviceConfig = {
    # Builds were throttled repeatedly at 9 GiB with 1 GiB of swap, stalling
    # while cold pages had nowhere to go. Interactive protection now absorbs
    # the larger budget.
    MemoryHigh = 12 * 1024 * 1024 * 1024;
    MemoryMax = 14 * 1024 * 1024 * 1024;
    MemorySwapMax = 4 * 1024 * 1024 * 1024;
    # No CPUQuota: builders may use idle CPUs, and scheduling weights yield
    # them to the user slice under contention.
    CPUWeight = 50;
  };

  # This is an existing installation. Keep its original compatibility version;
  # it must never be raised to match the current nixpkgs release.
  system.stateVersion = "23.11";

  # Region and language are properties of this workstation. Keep the RTC in
  # UTC: it is robust across daylight-saving transitions and avoids making the
  # firmware clock depend on the configured display timezone. If this machine
  # continues to boot native Windows, configure that installation for UTC too.
  time = {
    inherit (config.site) timeZone;
    hardwareClockInLocalTime = false;
  };
  i18n.defaultLocale = "en_US.UTF-8";

  # This desktop uses the established GNOME Keyring Secret Service and GCR SSH
  # agent. Keep OpenSSH's legacy agent off so applications have one predictable
  # SSH_AUTH_SOCK. oo7 also depends on a PAM-supplied password, so it would not
  # improve the headless-login flow and would require a separate keyring-data
  # migration.
  security.desktopKeyring.enable = true;
  programs.ssh.startAgent = false;
  # GVfs starts wsdd on demand when GNOME Files browses Windows network shares.
  # Supply its upstream executable so the discovery backend can start.
  environment.systemPackages = with pkgs; [
    dix # NH compares closures on the remote target.
    wsdd
  ];

  # Greetd supplies the login password to GNOME Keyring. Hyprlock retains
  # the same hook for later session unlocks; the boot PIN is independent.
  # Use upstream authentication controls with the independent GL cleanup repair.
  programs.hyprlock = {
    enable = true;
    package = pkgs.hyprlock;
  };
  security.pam.services = {
    hyprlock = {
      enableGnomeKeyring = true;
      # This desktop uses password authentication and has no fingerprint reader.
      fprintAuth = false;
      allowNullPassword = false;
      failDelay = {
        enable = true;
        delay = 3000000;
      };
    };

    # NixOS enables the Keyring hooks for `login`, which greetd's interactive
    # path includes. Also enable the password-change hook: otherwise a later
    # `passwd` change can leave the Login keyring encrypted with an obsolete
    # password and cause the separate prompt Helium reported.
    passwd.enableGnomeKeyring = true;
  };

  assertions = [
    {
      assertion = !(config.services.greetd.settings ? initial_session);
      message = "The desktop requires authenticated greetd login.";
    }
  ];

  # This password-based greetd stack includes PAM's `login` service. Reject
  # null-password accounts despite the permissive shadow-program default,
  # retain a short failure delay against rapid local guessing, and show the
  # most recent successful login for basic user-visible auditing. `su` is
  # intentionally limited to wheel administrators; remote SSH passwords are
  # already disabled in the SSH policy. Do not enable pam_gnupg: this account
  # has no managed private-key/keygrip preset configuration to unlock.
  security.pam.services = {
    login = {
      # First login supplies the password that opens GNOME Keyring.
      fprintAuth = false;
      allowNullPassword = lib.mkForce false;
      failDelay = {
        enable = true;
        delay = 3000000;
      };
      lastlog = {
        enable = true;
        silent = false;
      };
      gnupg.enable = false;
    };
    su.requireWheel = true;
  };

  # NTS authenticates time received over NTP. Use two independent public
  # providers instead of an NTP pool: NTS cannot safely be assumed for a pool
  # member, and Cloudflare's anycast endpoint keeps latency low on this US
  # desktop while Netnod supplies an independent trust domain.
  services.chrony = {
    enableNTS = true;
    servers = [
      "time.cloudflare.com"
      "nts.netnod.se"
    ];
  };

  # Firmware mode and NVRAM ownership are properties of this physical host.
  # Shared boot modules only add policy after a host selects its loader.
  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot.enable = true;
    # Keep the generation menu visible for rollback or alternate boot entries.
    timeout = 3;
  };

  # This desktop's ESP is 1 GiB.  Reserve enough space for systemd-boot
  # generations and a safely staged firmware capsule; a firmware update will
  # fail closed rather than crowd the ESP.  Capsule delivery remains fwupd's
  # vendor-detected default, while MSI BIOS images continue to use M-Flash.
  services.fwupd.uefiCapsuleSettings.RequireESPFreeSpace = 128;

  # /tmp reached roughly 15 GiB on this 30 GiB workstation. tmpfs keeps its
  # contents in memory (and can swap them), so large development caches and
  # abandoned scratch trees competed directly with the desktop and build
  # budgets. Keep /tmp on the root filesystem and let the standard tmpfiles
  # timer expire old contents. A recursive purge here delayed sysinit by
  # more than six minutes when many development files had accumulated.
  boot.tmp = {
    useTmpfs = false;
    cleanOnBoot = false;
  };

  users.users.${config.system.primaryUser} = {
    isNormalUser = true;
    uid = 1000;
    linger = true;
    # wheel is required for administration. GPU devices are granted through
    # logind/udev ACLs to the active graphical session. `tss` permits access
    # to the kernel TPM resource manager for deliberate TPM key management, not the raw TPM device. Rootless
    # Docker needs no root-equivalent docker group.
    extraGroups = [
      "wheel"
      config.system.primaryUser
      "tss"
    ];
    openssh.authorizedKeys.keys = [
      "${lib.removeSuffix "\n" (builtins.readFile config.site.keys.macbook.login)} deployment-client"
    ];
  };

  # nix-seal gives the desktop user's runtime secrets a private matching group
  # without changing the account's existing primary group.
  users.groups.${config.system.primaryUser} = { };

  # A NixOS deployment can execute arbitrary root activation code, so the
  # deploy credential is already root-equivalent. Authorize the MacBook key
  # directly for root instead of transmitting an interactive sudo password.
  # `restrict` removes interactive forwarding/agent/TTY capabilities from
  # this deployment-only root login; normal administration uses the primary account.
  users.users.root.openssh.authorizedKeys.keys = [
    "restrict ${lib.removeSuffix "\n" (builtins.readFile config.site.keys.macbook.desktopDeploy)} desktop-deployment"
  ];

  system.activationSafety.enable = true;
  system.activationSafety.deploymentIdentity = "private-desktop";

}
