{ lib, ... }: {
  # A builder killed by memory pressure should not terminate the daemon and
  # disconnect unrelated clients. Resource ceilings remain host policy.
  systemd.services.nix-daemon.serviceConfig.OOMPolicy = lib.mkDefault "continue";
}
