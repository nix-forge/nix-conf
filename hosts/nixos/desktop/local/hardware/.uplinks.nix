# Names of the physical links that reach the LAN. The wired name is assigned by
# networking.nix; IWD keeps the kernel's name for the wireless adapter.
rec {
  wired = "lan0";
  wireless = "wlan0";
  all = [
    wired
    wireless
  ];
  # Members of an nftables interface set.
  nftNames = builtins.concatStringsSep ", " (map (name: ''"${name}"'') all);
}
