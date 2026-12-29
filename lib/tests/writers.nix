{ lib, myLib }:
let
  inherit (myLib.writers) checkedShellText writeShellApplication;
  checker = ./fixtures/text-rendering/context.txt;
  # Stand in for the derivation that runs the shell checks.
  checking.pkgs.writeTextFile = _: checker;
  passthrough.pkgs.writeShellApplication = lib.id;
  fragment = "printf '%s' @literal@\n";
  checked = checkedShellText checking {
    name = "fragment";
    text = fragment;
  };
  application = writeShellApplication passthrough {
    name = "example";
    text = "echo @value@";
    replacements.value = lib.escapeShellArg "a b";
    runtimeInputs = [ ];
  };
in
{
  testCheckedTextIsUnchanged = {
    expr = checked;
    expected = fragment;
  };
  testCheckedTextRendersReplacements = {
    expr = checkedShellText checking {
      name = "fragment";
      text = "echo @value@";
      replacements.value = "rendered";
    };
    expected = "echo rendered";
  };
  testCheckedTextDependsOnChecker = {
    expr = builtins.hasAttr (builtins.unsafeDiscardStringContext "${checker}") (
      builtins.getContext checked
    );
    expected = true;
  };
  testApplicationRendersText = {
    expr = {
      inherit (application) name text runtimeInputs;
      passesReplacements = application ? replacements;
      addsCheckPhase = application ? checkPhase;
    };
    expected = {
      name = "example";
      text = "echo 'a b'";
      runtimeInputs = [ ];
      passesReplacements = false;
      addsCheckPhase = true;
    };
  };
  testApplicationRejectsCheckPhase = {
    expr = writeShellApplication passthrough {
      name = "example";
      text = "true";
      checkPhase = "true";
    };
    expectedError.type = "AssertionError";
  };
}
