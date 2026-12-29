{
  imports = [ ../default.nix ];
  programs.vscode.catalogExtensionIds = [ "nomicfoundation.hardhat-solidity" ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[solidity]"."editor.defaultFormatter" = "NomicFoundation.hardhat-solidity";
      "solidity.telemetry" = false;
    };
  };
}
