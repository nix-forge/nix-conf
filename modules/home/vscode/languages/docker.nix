{ config, lib, ... }: {
  imports = [ ../default.nix ];
  options.programs.vscode.docker.enable = lib.mkEnableOption "VS Code Docker integration" // {
    default = true;
  };

  config.programs.vscode = lib.mkIf config.programs.vscode.docker.enable {
    catalogExtensionIds = [
      "ms-azuretools.vscode-containers"
      "ms-vscode-remote.remote-containers"
    ];

    profiles.default.userSettings = {
      "[dockerfile]" = {
        "editor.defaultFormatter" = "ms-azuretools.vscode-containers";
        "editor.tabSize" = 2;
      };
      "[dockercompose]" = {
        "editor.defaultFormatter" = "redhat.vscode-yaml";
        "editor.tabSize" = 2;
      };
    };
  };
}
