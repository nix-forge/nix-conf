{ lib, ... }: {
  # The desktop transfers realized closures to this service host.
  nix.settings = {
    max-jobs = lib.mkForce 0;
    builders = lib.mkForce "";
    cores = lib.mkForce 2;
  };
  systemd.services.nix-daemon.serviceConfig = {
    MemoryHigh = "384M";
    MemoryMax = "512M";
    MemorySwapMax = "128M";
    CPUWeight = 25;
    IOWeight = 25;
  };
}
