let
  network = builtins.fromJSON (builtins.readFile ./network.json);
in
network
// {
  # Key exchange pinned for port 22 connections between the managed machines.
  sshKeyExchange = "mlkem768nistp256-sha256";
  # WireGuard peers of the owner's own devices. Other peers on the VPN reach
  # only the services that admit the whole VPN network.
  personalVpnClientCIDRs = [
    "192.168.3.2/32"
    "192.168.3.3/32"
  ];
  macbook = network.macbook // {
    mdnsName = "${network.macbook.localHostName}.local";
  };
  raspberryPi = network.raspberryPi // {
    # HTTPS sites the Pi publishes. Its configuration asserts this list, so
    # that other machines can link them without evaluating the Pi.
    httpsSites = [
      "homebridge"
      "scrypted"
    ];
    # Pi administration is available from the trusted LAN and the VPN.
    adminClientCIDRs = with network; [
      trustedLanCIDR
      wireguardVpnCIDR
    ];
  };
}
