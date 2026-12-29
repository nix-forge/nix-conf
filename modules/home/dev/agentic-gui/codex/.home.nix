# Declared apart from settings.nix so consumers can read the state directory
# without also taking ownership of the Codex configuration.
{ config, lib, ... }: {
  options.programs.chatgpt.codexHome = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default =
      if config.home.preferXdgDirectories then
        "${config.xdg.configHome}/codex"
      else
        "${config.home.homeDirectory}/.codex";
    description = "Codex state directory matching Home Manager's directory preference, shared by the CLI default and writable settings merger.";
  };
}
