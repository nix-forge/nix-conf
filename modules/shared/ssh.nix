let
  # Block RSA keys and signatures, including RSA-SHA2 and SSH certificates.
  rsaExclusions = {
    CASignatureAlgorithms = "-ssh-rsa*,rsa-sha2-*";
    HostKeyAlgorithms = "-ssh-rsa*,rsa-sha2-*";
    PubkeyAcceptedAlgorithms = "-ssh-rsa*,rsa-sha2-*";
  };
  renderRsaExclusions =
    lib: lib.concatStringsSep "\n" (lib.mapAttrsToList (name: value: "${name} ${value}") rsaExclusions);
in
{
  nixos = { config, lib, ... }: {
    imports = [ ../nixos/system/package-build-platform.nix ];

    programs.ssh.package = config.system.packageBuild.pkgs.openssh;
    programs.ssh.extraConfig = lib.mkBefore (renderRsaExclusions lib);

    # This module owns portable daemon policy only. Hosts retain ownership of
    # reachability, listener addresses and ports, allowed accounts, and root
    # access because those choices depend on each machine's recovery path.
    services.openssh = {
      enable = true;
      openFirewall = lib.mkDefault false;

      # Keep SSH ready for administration. Socket activation is a good fit
      # for disposable servers, but it makes a host's management path less
      # predictable for little saving on an always-on machine.
      startWhenNeeded = lib.mkDefault false;

      hostKeys = [
        {
          type = "ed25519";
          path = "/etc/ssh/ssh_host_ed25519_key";
        }
        {
          type = "mldsa44-ed25519";
          path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
        }
      ];

      settings = rsaExclusions // {
        # Keys are the only interactive authentication method. PAM still
        # creates sessions and applies account policy without re-enabling
        # password authentication.
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitEmptyPasswords = false;
        PubkeyAuthentication = true;
        AuthenticationMethods = "publickey";
        UsePAM = true;

        # Keep remote GUI access and agent forwarding opt-in at the host.
        # Local and loopback-only port forwarding remain available for
        # ordinary SSH workflows such as ProxyJump and development tunnels.
        X11Forwarding = false;
        AllowAgentForwarding = false;
        GatewayPorts = "no";
        PermitTunnel = "no";
        PermitUserEnvironment = false;

        # The maintained NixOS algorithm defaults track supported OpenSSH
        # releases, including its hybrid post-quantum key exchange. Do not
        # freeze ciphers, MACs, or KEX lists in this module.

        Compression = false;
        TCPKeepAlive = false;
        ClientAliveInterval = 300;
        ClientAliveCountMax = 3;

        # Bound pre-authentication work. Per-source penalties remain at
        # OpenSSH's current default and complement these admission limits.
        LoginGraceTime = 30;
        MaxAuthTries = 4;
        MaxStartups = "10:30:60";
        UseDns = false;
        StreamLocalBindUnlink = true;
        LogLevel = "VERBOSE";
      };
    };
  };

  homeManager =
    {
      config,
      lib,
      myLib,
      pkgs,

      ...
    }:
    let
      controlPathDir = "${config.home.homeDirectory}/.ssh/cm";
      githubHostKey = pkgs.writeText "github-ssh-known-hosts" ''
        github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
      '';
    in
    {
      programs.ssh = {
        enable = true;
        # Render host-specific rules before the shared client defaults.
        enableDefaultConfig = false;

        settings = {
          "*.local" = {
            Compression = false;
            ConnectTimeout = "3";
          };

          # GitHub's SSH endpoint on port 443 avoids networks that block or
          # inspect outbound port 22. Keep the public aliases so existing Git
          # remotes continue to work without URL rewrites.
          "github.com gist.github.com ssh.github.com" = {
            HostName = "ssh.github.com";
            Port = 443;
            User = "git";
            # https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
            HostKeyAlias = "github.com";
            HostKeyAlgorithms = "ssh-ed25519";
            GlobalKnownHostsFile = "${githubHostKey}";
            UserKnownHostsFile = "/dev/null";
            StrictHostKeyChecking = true;
            UpdateHostKeys = false;
            # https://github.blog/changelog/2026-09-22-security-improvements-for-ssh/
            KexAlgorithms = "mlkem768x25519-sha256";
            ControlPath = "${controlPathDir}/github-mlkem-%C";
          };

          # These forges use a fixed SSH account. Identities belong in local
          # profile rules, so users can choose the key they want to present.
          "gitlab.com codeberg.org".User = "git";

          "*" = rsaExclusions // {
            ForwardAgent = false;
            ForwardX11 = false;
            Compression = false;

            ServerAliveInterval = 60;
            ServerAliveCountMax = 3;
            TCPKeepAlive = "no";
            ConnectTimeout = "10";
            ConnectionAttempts = "2";

            HashKnownHosts = true;
            StrictHostKeyChecking = "accept-new";
            UpdateHostKeys = "yes";

            # Reuse authenticated connections without exposing a predictable
            # socket name. The parent is mode 0700 and stale sockets are safe
            # to replace during a later connection.
            ControlMaster = "auto";
            ControlPath = "${controlPathDir}/%C";
            ControlPersist = "10m";
            StreamLocalBindUnlink = "yes";

            # A requested forward must be established before SSH starts the
            # remote command. This prevents quietly running a command without
            # the tunnel it depends on.
            ExitOnForwardFailure = "yes";
          };
        };
      };

      systemd.user.tmpfiles.rules = lib.mkIf pkgs.stdenv.hostPlatform.isLinux [
        "d ${lib.replaceStrings [ "%" ] [ "%%" ] (builtins.toJSON controlPathDir)} 0700 - - -"
      ];

      home.activation.sshControlPathDir = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
        lib.hm.dag.entryAfter [ "writeBoundary" ] (
          myLib.writers.checkedShellText { inherit pkgs; } {
            name = "prepare-control-path-directory";
            text = ''
              run ${lib.getExe' pkgs.coreutils "install"} -d -m 0700 -- ${lib.escapeShellArg controlPathDir}
            '';
          }
        )
      );
    };

  # macOS Remote Login is configured by each host through services.openssh.
  # Attached Home Manager profiles receive the portable client policy above.
  # Keep Apple's ssh binary so UseKeychain continues to work.
  darwin = { lib, ... }: {
    services.openssh.hostKeys = [
      {
        type = "ed25519";
        path = "/etc/ssh/ssh_host_ed25519_key";
      }
    ];
    environment.etc."ssh/ssh_config.d/097-nix-conf-crypto.conf".text = renderRsaExclusions lib;
    environment.etc."ssh/sshd_config.d/097-nix-conf-crypto.conf".text = renderRsaExclusions lib;
  };
}
