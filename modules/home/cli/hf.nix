{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.huggingface-cli;
in
{
  options.programs.huggingface-cli.tokenFile = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "/run/secrets/hf-token";
    description = "Runtime file holding the Hugging Face access token. Must not be a store path.";
  };

  config = {
    home.packages = [ pkgs.python3Packages.huggingface-hub ];

    home.sessionVariables = lib.mkIf (cfg.tokenFile != null) { HF_TOKEN_PATH = cfg.tokenFile; };
  };
}
