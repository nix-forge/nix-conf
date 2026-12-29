_: {
  reason = "MicroSocks accepts authentication only through argv, exposing decrypted systemd credentials during process startup.";
  upstream = "https://github.com/rofl0r/microsocks/blob/v1.0.5/sockssrv.c";
  removal = "Upstream supports private username/password files and passes the credential-file authentication regression.";
  reviewedSources = {
    "pkgs/by-name/mi/microsocks" = "58915c5fa63fcbbc5324ff4b0ba8cdc9446c692f996ac88f46f11ea29aa87f18";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      passthru = (old.passthru or { }) // {
        supportsCredentialFiles = true;
      };
      patches = (old.patches or [ ]) ++ [ ./patches/microsocks-credential-files.patch ];
    });
}
