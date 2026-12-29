{ lib, pkgs, ... }: {
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [
    "jnoortheen.nix-ide"
    "ionutvmi.path-autocomplete"
  ];
  programs.vscode.profiles.default = {
    userSettings = {
      "nix.enableLanguageServer" = true;
      # The client labels all nixd stderr as errors, including protocol tracing.
      "nix.serverPath" = [
        (lib.getExe pkgs.nixd)
        "--log=error"
      ];
      "nix.serverSettings".nixd = {
        formatting.command = [
          "${lib.getExe pkgs.nixfmt}"
          "--width=100"
          "--indent=2"
          "--strict"
        ];
      };

      "[nix]" = {
        "editor.stickyScroll.enabled" = false;
        "path-autocomplete.triggerOutsideStrings" = true;
        "path-autocomplete.enableFolderTrailingSlash" = false;
        "editor.defaultFormatter" = "jnoortheen.nix-ide";
        "editor.formatOnType" = false;
      };
    };
  };
}
