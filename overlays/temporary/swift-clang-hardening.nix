{ myLib, pkgs, ... }:
let
  inherit (pkgs) lib;
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  ccSuffix = lib.replaceStrings [ "-" ] [ "_" ] pkgs.stdenv.hostPlatform.config;
  swiftc = pkgs.writeTextFile {
    name = "swiftc-hardening-wrapper";
    executable = true;
    text = checkedShellText {
      name = "swiftc-hardening-wrapper";
      # The compiler supplies hardeningCFlagsBefore and hardeningCFlagsAfter.
      shellcheckFlags = [ "--exclude=SC2154" ];
      text = ''
        #!${pkgs.bash}/bin/bash
        if [[ -n "''${NIX_HARDENING_ENABLE-}" ]]; then
          export NIX_HARDENING_ENABLE_${ccSuffix}="$NIX_HARDENING_ENABLE"
        fi
        # The compiler wrapper provides these arrays at runtime.
        # shellcheck source=/dev/null
        source ${pkgs.stdenv.cc}/nix-support/add-hardening.sh
        flags=()
        for flag in "''${hardeningCFlagsBefore[@]}"; do
          flags+=(-Xcc "$flag")
        done
        for flag in ''${NIX_CFLAGS_COMPILE_BEFORE-}; do
          flags+=(-Xcc "$flag")
        done
        for flag in "''${hardeningCFlagsAfter[@]}"; do
          flags+=(-Xcc "$flag")
        done
        for flag in ''${NIX_CFLAGS_COMPILE-}; do
          flags+=(-Xcc "$flag")
        done
        if (( ''${NIX_DEBUG:-0} >= 1 )); then
          printf 'Swift Clang flags:' >&2
          printf ' %q' "''${hardeningCFlagsBefore[@]}" "''${hardeningCFlagsAfter[@]}" >&2
          printf '\n' >&2
        fi
        # SwiftPM's link environment can omit command-line tools from PATH.
        driver_directory=''${0%/*}
        if [[ "$driver_directory" == "$0" ]]; then
          driver_directory=.
        fi
        exec -a "$0" "''${driver_directory:-/}/swift-driver" "''${flags[@]}" "$@"
      '';
    };
  };
in
{
  reason = "The unwrapped Swift driver does not forward cc-wrapper hardening flags to its Clang importer.";
  upstream = "https://github.com/NixOS/nixpkgs/pull/566624";
  removal = "The pinned Swift compiler forwards cc-wrapper hardening flags to Clang and passes the native probe.";
  evidence = [ "https://github.com/nix-forge/nix-conf/actions/runs/38312707376/job/115022124354" ];
  reviewedSources = {
    "pkgs/build-support/cc-wrapper/add-hardening.sh" =
      "3f6290c4db193aca54ac106b4c743d52c149fef7ecb6ab01d790a5f64b38c3ac";
    "pkgs/development/compilers/swift/by-name/sw/swiftc" =
      "1d8b356ba8ccf4c4def55ae2565d847f38ecb558175a563044a1dd41b654b7bb";
    "pkgs/development/compilers/swift/by-name/sw/swift" =
      "a999df6bf65a04b9352a25907e7d93eea34eb1484aa8d914fab4eb02f1622078";
    "pkgs/development/compilers/swift/by-name/sw/swift-driver" =
      "2f2262066ac108dec1b4cd61f6f37510403a3bb291a3130c572631dd64a5dd14";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      buildCommand =
        old.buildCommand
        + checkedShellText {
          name = "install-swift-hardening-wrapper";
          text = ''
            # Keep swift-driver in place and install the checked wrapper alongside it.
            # stdenv sets out in the build environment.
            # shellcheck disable=SC2154
            test "$(readlink "$out/bin/swiftc")" = swift-driver
            chmod u+w "$out/bin"
            rm "$out/bin/swiftc"
            install -m 0755 ${swiftc} "$out/bin/swiftc"
            chmod u-w "$out/bin"
          '';
        };
    });
}
