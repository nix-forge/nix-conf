{
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [ "mathworks.language-matlab" ];
  programs.vscode.profiles.default = {
    # MATLAB installation/licensing and runtime connections remain user-owned.
    userSettings = {
      # Formatter schema values preserve the publisher's manifest casing.
      "[matlab]"."editor.defaultFormatter" = "MathWorks.language-matlab";
      "MATLAB.telemetry" = false;
      "MATLAB.matlabConnectionTiming" = "onDemand";
    };
  };
}
