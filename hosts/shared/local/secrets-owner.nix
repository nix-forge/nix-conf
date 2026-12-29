# Whose secrets this machine or home receives. In a fork, `nix-seal init` makes a
# directory of your own and prints these two lines for it.
{
  nixSeal = {
    directory = ../../../secrets/ianmh;
    trustedSigners = [
      "c2f3a51e30817da30055b47e23115c9d62b01dc88c74ef9d570f5ae57ed892c2dfd4d84c2b9b2249cea5d046620d8a8ddfd5942d0148c6e688daa3333db8c775"
    ];
  };
}
