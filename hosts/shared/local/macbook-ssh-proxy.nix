{ pkgs, myLib }:
let
  inherit (pkgs) lib;
  inherit ((import ./network-topology.nix).macbook) mdnsName;
in
myLib.writers.writeShellScript { inherit pkgs; } "macbook-ssh-connect" ''
  set -euo pipefail
  port="''${1:?missing SSH port}"
  # Discover the current DHCP address. SSH verifies the host pin independently.
  address=$(
    ${lib.getExe' pkgs.systemd "resolvectl"} query --protocol=mdns --type=A --json=short --legend=no \
      ${lib.escapeShellArg mdnsName} |
      ${lib.getExe pkgs.jq} -ers '
        map(.address | select(type == "array" and length == 4) | join("."))
        | unique
        | if length == 1 then .[0] else error("Expected one MacBook IPv4 address from mDNS") end
      '
  )
  # Hand the connected TCP socket to SSH.
  exec ${lib.getExe' pkgs.netcat-openbsd "nc"} -4 -F -- "$address" "$port"
''
