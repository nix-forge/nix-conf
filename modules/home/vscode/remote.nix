{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vscode;
  # Home Manager creates no profile until something is declared in it.
  userSettings = cfg.profiles.default.userSettings or { };
  jsonFormat = pkgs.formats.json { };
  json5 = pkgs.python3Packages.toPythonApplication pkgs.python3Packages.json5;
  settingsPath = "${config.home.homeDirectory}/.vscode-server/data/Machine/settings.json";
  clientSettings = cfg.remote.clientSettings;
  machineSettings = removeAttrs userSettings (builtins.attrNames clientSettings);
in
{
  imports = [ ./.extension-state.nix ];

  options.programs.vscode.remote = {
    enable =
      lib.mkEnableOption ''
        the declarative Remote SSH extension host, using this machine's default
        profile extensions and settings
      ''
      // {
        default = true;
      };

    clientSettings = lib.mkOption {
      type = lib.types.attrsOf jsonFormat.type;
      default = { };
      description = ''
        Application settings for connections initiated from this machine's
        VS Code client. These settings are excluded from the server settings
        offered to connecting clients.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && clientSettings != { }) {
      programs.vscode.profiles.default.userSettings = clientSettings;
    })
    (lib.mkIf (cfg.enable && cfg.remote.enable) {
      assertions = [
        {
          assertion = builtins.isAttrs userSettings;
          message = "VS Code's declarative Remote SSH host requires attribute-set userSettings.";
        }
      ];

      # Destination settings override client tool paths. The live file belongs
      # to VS Code and can also hold user changes outside the declared keys.
      home.activation.mergeVscodeRemoteSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          # Remove copies left by earlier generations only if their values
          # still match the declared client settings.
          jqOperation = ''
            ${builtins.toJSON clientSettings} as $client
            | reduce ($client | keys[]) as $key ($dynamic;
                if .[$key] == $client[$key] then del(.[$key]) else . end
              ) * $static
          '';
          path = settingsPath;
          staticSettings = jsonFormat.generate "vscode-remote-settings.json" machineSettings;
          reader = "${lib.getExe json5} --as-json";
          mode = "600";
        }
      );
    })
  ];
}
