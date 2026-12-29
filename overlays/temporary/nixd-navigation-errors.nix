_: {
  reason = "Nixd reports a normal absence of a navigable file or a variable under the cursor as an editor error.";
  upstream = "https://github.com/nix-community/nixd/tree/2.9.5/nixd/lib/Controller";
  removal = "Unmodified Nixd handles directory paths without default.nix and highlight requests on nonvariables without reporting errors.";
  reviewedSources = {
    "pkgs/development/tools/language-servers/nixd" =
      "d3630f26a6f13a1ae2d5bbc65da566fc73ad3e96785f763e5e8415a0195fd844";
  };
  inputPath = [ "nixpkgs" ];
  affectedVersions = {
    from = "2.9.5";
    until = "2.9.6";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/nixd-navigation-errors.patch ];
    });
}
