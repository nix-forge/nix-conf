let
  network = import ./network-topology.nix;
  inherit (network) postQuantumSshPort sshKeyExchange;
  keys = import ./keys;
in
{
  desktop = {
    address = network.desktopTrustedAddress;
    port = postQuantumSshPort;
    hostKeyFile = keys.desktop.hostMlDsa;
  };
  macbook = {
    address = network.macbook.mdnsName;
    port = postQuantumSshPort;
    hostKeyAlias = "macbook-pq";
    hostKeyFile = keys.macbook.hostMlDsa;
  };
  # Apple's own SSH server on the same Mac. It has no ML-DSA signatures, but its
  # key exchange is post-quantum too.
  macbookSystem = {
    address = network.macbook.mdnsName;
    port = 22;
    hostKeyAlias = "macbook";
    hostKeyFile = keys.macbook.host;
    algorithms = ''
      HostKeyAlgorithms ssh-ed25519
      PubkeyAcceptedAlgorithms ssh-ed25519
      KexAlgorithms ${sshKeyExchange}
    '';
  };
  raspberryPi = {
    address = network.raspberryPi.serverAddress;
    port = postQuantumSshPort;
    hostKeyFile = keys.raspberryPi.hostMlDsa;
  };
}
