{ lib }:
let
  parameterSet = "87";
  signature = "ssh-mldsa-${parameterSet}";
  algorithms = ''
    HostKeyAlgorithms ${signature}
    PubkeyAcceptedAlgorithms ${signature}
    KexAlgorithms mlkem1024nistp384-sha384
    Ciphers aes256-gcm@openssh.com
  '';
  package = pkgs: pkgs.callPackage ../../pkgs/pkgs/by-name/pk/pkix-ssh/package.nix { };
in
{
  inherit package;

  serverPolicy = algorithms + ''
    CASignatureAlgorithms ${signature}
    StrictModes yes
    UsePAM yes
    AuthenticationMethods publickey
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    PermitEmptyPasswords no
    PubkeyAuthentication yes
    PermitRootLogin prohibit-password
    DisableForwarding yes
    PermitUserEnvironment no
    Compression no
    LoginGraceTime 30
    MaxAuthTries 4
    UseDNS no
    Subsystem sftp internal-sftp
  '';

  generateHostKey =
    ssh: path:
    ''${lib.getExe' ssh "ssh-keygen"} -q -t mldsa -b ${parameterSet} -N "" -f ${lib.escapeShellArg path}'';

  # NH appends command-line multiplexing options. Give this policy precedence.
  nhSshOptions = config: "-F ${config} -o ControlMaster=no -o ControlPath=none";

  clientConfig =
    {
      pkgs,
      name,
      target,
      identityFile,
      fdProxy ? null,
    }:
    let
      inherit (target) address port hostKeyFile;
      hostKeyAlias = target.hostKeyAlias or null;
      targetAlgorithms = target.algorithms or algorithms;
      pinName =
        if hostKeyAlias != null then
          hostKeyAlias
        else if port == 22 then
          address
        else
          "[${address}]:${toString port}";
      hostKey = lib.removeSuffix "\n" (builtins.readFile hostKeyFile);
      knownHosts = pkgs.writeText "${name}-known-hosts" "${pinName} ${hostKey}\n";
    in
    # Keep strict settings in force even if a caller passes the wrong host alias.
    pkgs.writeText "${name}-ssh-config" ''
      HostName ${address}
      Port ${toString port}
      User root
      AddressFamily inet
      ConnectTimeout 15
      ${lib.optionalString (hostKeyAlias != null) "HostKeyAlias ${hostKeyAlias}"}
      ${lib.optionalString (fdProxy != null) ''
        ProxyCommand ${fdProxy} %p
        ProxyUseFdpass yes
      ''}
      BatchMode yes
      IdentitiesOnly yes
      IdentityAgent none
      IdentityFile "${lib.escape [ "\\" "\"" ] identityFile}"
      StrictHostKeyChecking yes
      GlobalKnownHostsFile /dev/null
      UserKnownHostsFile ${knownHosts}
      ClearAllForwardings yes
      ControlPath none
      ${targetAlgorithms}
    '';
}
