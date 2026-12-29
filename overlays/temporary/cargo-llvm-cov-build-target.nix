_: {
  reason = "Nixpkgs sets CARGO_BUILD_TARGET for checks, which moves the build script directory that a test for Rust 1.100 and newer reads, so the package fails its own test suite.";
  upstream = "https://github.com/taiki-e/cargo-llvm-cov/blob/v0.9.4/tests/test.rs";
  removal = "The unmodified package passes the issue520 test with Rust 1.100 or newer.";
  reviewedSources = {
    "pkgs/by-name/ca/cargo-llvm-cov" =
      "cfc1243f542942743593832faf738361e35f778700ec2cbe75142da5666bcf38";
    "pkgs/build-support/rust/lib/default.nix" =
      "be1e34fa9b84541f82f05668fe8eb4489979c95bb5e6f6b451391f1fa20f004a";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/cargo-llvm-cov-build-target.patch ];
    });
}
