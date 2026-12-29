{
  homeManager =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      design = (import ./design.nix).render { inherit config; };
    in
    {
      key = "nix-conf/stylix/authentication/homeManager";
      imports = [ (import ../../profile.nix).homeManager ];
      # The lock screen; the login screen takes the same settings in ./nixos.nix.
      config = lib.optionalAttrs (options ? desktop.lockScreen) (
        lib.mkIf (config.stylix.enable && config.desktop.lockScreen.enable) {
          desktop.lockScreen.settings = design.screen;
        }
      );
    };
}
