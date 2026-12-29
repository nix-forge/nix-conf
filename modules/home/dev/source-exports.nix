# The remote verifier must be a trusted native package, not snapshot-supplied code.
{ pkgs, ... }: { home.packages = [ pkgs.workstation-runtime.macSource ]; }
