{ lib, ... }: {
  perSystem =
    { config, pkgs, ... }:
    let
      root = ../.;
      site = ../site;
    in
    {
      packages.documentation = pkgs.buildNpmPackage {
        name = "nix-conf-documentation";
        # The generator reads module file names, and the link check reads README.md.
        src = lib.fileset.toSource {
          inherit root;
          fileset = lib.fileset.unions [
            ../README.md
            ../modules
            (lib.fileset.fromSource (lib.sources.cleanSource site))
          ];
        };
        sourceRoot = "source/site";

        # package-lock.json has every hash, so an update changes nothing here.
        npmDeps = pkgs.importNpmLock { npmRoot = site; };
        inherit (pkgs.importNpmLock) npmConfigHook;

        env.NEXT_TELEMETRY_DISABLED = 1;
        preBuild = ''
          cp -rL ${config.packages.docs-data} data
        '';
        postBuild = ''
          npm run check
        '';
        installPhase = ''
          runHook preInstall
          cp -r out "$out"
          runHook postInstall
        '';
      };

      packages.documentation-preview = pkgs.writeShellApplication {
        name = "documentation-preview";
        runtimeInputs = [ pkgs.static-web-server ];
        text = ''
          echo "http://127.0.0.1:4321/nix-conf/"
          exec static-web-server --host 127.0.0.1 --port 4321 --root ${
            # A copy, because the server refuses links that leave its root.
            pkgs.runCommand "documentation-root" { }
              "install -d $out && cp -r ${config.packages.documentation} $out/nix-conf"
          } --log-level error
        '';
      };
    };
}
