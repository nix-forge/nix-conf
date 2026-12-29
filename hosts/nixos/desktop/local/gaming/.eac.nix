# Import explicitly after the signed fan driver and the primary Secure Boot
# path have been verified on the desktop.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  packages = inputs.nixpkgs-personal.packages.x86_64-linux;
  inherit (packages.cachyos-eac-zen4) kernelPackages;
  hasSignedFanDriver = kernelPackages ? nct6687d;
  service = "easyanticheat_eos";
  executable = "/usr/local/bin/${service}";
in
{
  # Evaluate the ordinary fan and boot settings until the package set supplies
  # the vendor-signed module for this exact kernel release.
  boot.kernelPackages = lib.mkIf hasSignedFanDriver (lib.mkForce kernelPackages);
  boot.kernelParams = [
    "lockdown=integrity"
    "module.sig_enforce=1"
    "iommu.passthrough=0"
    "sysctl.kernel.kexec_load_disabled=1"
  ];
  security.lsm = lib.mkBefore [ "lockdown" ];

  assertions = [
    {
      assertion = hasSignedFanDriver;
      message = "The primary EAC kernel requires a CachyOS-signed nct6687d module for this kernel release.";
    }
    {
      assertion = !config.boot.lanzaboote.enable;
      message = "The primary EAC kernel requires a verified, vendor-signed boot path. This desktop still uses its locally signed Lanzaboote path.";
    }
    {
      assertion = lib.elem "bpf" config.security.lsm;
      message = "Easy Anti-Cheat Linux v2 requires the BPF Linux security module.";
    }
  ];

  environment.systemPackages = [ pkgs.epic-games-launcher ];
  security.polkit.enablePkexecWrapper = lib.mkForce true;
  programs.nix-ld = {
    enable = true;
    libraries = [
      pkgs.systemd
      pkgs.stdenv.cc.cc.lib
    ];
  };

  # Epic's installer puts the service executable here. NixOS owns the units.
  systemd.tmpfiles.rules = [
    "d /usr/local/bin 0755 root root - -"
    "d /usr/lib/systemd/system/sockets.target.d 0755 root root - -"
  ];
  systemd.sockets.${service} = {
    wantedBy = [ "sockets.target" ];
    socketConfig.ListenSequentialPacket = "@${service}";
  };
  systemd.services.${service} = {
    requires = [ "${service}.socket" ];
    unitConfig.ConditionPathExists = executable;
    serviceConfig = {
      Type = "notify";
      ExecStart = executable;
    };
    environment = {
      NIX_LD = pkgs.stdenv.cc.bintools.dynamicLinker;
      NIX_LD_LIBRARY_PATH = lib.makeLibraryPath config.programs.nix-ld.libraries;
    };
  };
}
