# The privileged helper, the `windows-vm` CLI, the setup wizard and their sudo rule.
{
  config,
  lib,
  pkgs,
  qemuPackage,
  mkControl,
  libvirtUri,
  normalizedIsoSha256,
  answerTemplate,
  bootstrapScript,
  baselineTest,
  guestBaseline,
  recipeFingerprint,
  runtimeDefinition,
  installerDefinition,
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;
  inherit (import ./.layout.nix { inherit config pkgs; })
    diskPath
    isoPath
    stateDirectory
    privateDirectory
    runtimeDirectory
    installMarker
    seedIso
    primeDisk
    virtioIso
    qemuUser
    qemuGroup
    mediaInspectorUser
    mediaInspectorGroup
    mediaInspectionDirectory
    ;
  inherit (lib) getExe getExe';
  inherit (import ../../../.runtime-packages.nix pkgs) libvirtRuntimeTools libvirtShutdown;

  isoSha256Path = "${isoPath}.sha256";
  passwordFile = "${runtimeDirectory}/administrator-password";
  authorizedKeysFile = "${stateDirectory}/authorized_keys";

  autologonArchive = pkgs.fetchurl {
    url = "https://download.sysinternals.com/files/AutoLogon.zip";
    hash = "sha256-mkd2JOpkiKz70s78w5L6wII4OjqNscbYZ68bQQ9HMbc=";
  };

  privilegedControl = mkControl "libvirt-windows-vm-control" "libexec" "windows-control" {
    inherit answerTemplate;
    inherit autologonArchive;
    inherit (cfg) autostart;
    inherit authorizedKeysFile;
    xmlHelper = getExe' libvirtRuntimeTools "libvirt-xml";
    inherit baselineTest;
    inherit bootstrapScript;
    inherit guestBaseline;
    chown = getExe' pkgs.coreutils "chown";
    cp = getExe' pkgs.coreutils "cp";
    inherit diskPath;
    inherit (cfg) diskSerial;
    diskSizeGiB = cfg.resources.diskSizeGiB;
    downloadPage = cfg.installation.downloadPage;
    env = getExe' pkgs.coreutils "env";
    guestName = cfg.name;
    guestUuid = lib.toLower cfg.uuid;
    imageName = cfg.installation.imageName;
    install = getExe' pkgs.coreutils "install";
    inherit installMarker;
    inherit installerDefinition;
    inherit isoPath;
    isoSha256 = normalizedIsoSha256;
    inherit libvirtUri;
    inherit mediaInspectionDirectory;
    inherit mediaInspectorGroup;
    inherit mediaInspectorUser;
    mv = getExe' pkgs.coreutils "mv";
    inherit passwordFile;
    inherit primeDisk;
    inherit privateDirectory;
    inherit recipeFingerprint;
    release = cfg.installation.release;
    inherit qemuGroup;
    qemuImg = getExe' qemuPackage "qemu-img";
    inherit qemuUser;
    rm = getExe' pkgs.coreutils "rm";
    inherit runtimeDefinition;
    inherit runtimeDirectory;
    inherit seedIso;
    seedRenderer = getExe' libvirtRuntimeTools "windows-vm-render-seed";
    sevenZip = getExe' pkgs.p7zip "7z";
    setpriv = getExe' pkgs.util-linux "setpriv";
    sha256sum = getExe' pkgs.coreutils "sha256sum";
    shutdownGuest = getExe libvirtShutdown;
    sshKeygen = getExe' pkgs.openssh "ssh-keygen";
    inherit stateDirectory;
    storageRoot = workstation.storage.root;
    virsh = getExe' config.virtualisation.libvirtd.package "virsh";
    inherit virtioIso;
    wiminfo = getExe' pkgs.wimlib "wiminfo";
    xorriso = getExe' pkgs.xorriso "xorriso";
  };

  windowsControlExecutable = "${privilegedControl}/libexec/libvirt-windows-vm-control";
  windowsCredentialPolicy = {
    guestName = cfg.name;
    privilegedControl = windowsControlExecutable;
    sudo = "${config.security.wrapperDir}/sudo";
  };

  setupWizard = mkControl "setup-windows-vm" "bin" "wizard" (
    windowsCredentialPolicy
    // {
      imageName = cfg.installation.imageName;
      isoFileName = cfg.installation.isoFileName;
      isoSha256 = normalizedIsoSha256;
      mediaDescription = cfg.installation.mediaDescription;
      inherit privateDirectory;
    }
  );

  windowsVmCli = mkControl "windows-vm" "bin" "windows-vm" (
    windowsCredentialPolicy
    // {
      curl = getExe pkgs.curl;
      install = getExe' pkgs.coreutils "install";
      isoLanguage = cfg.installation.isoLanguage;
      inherit isoPath;
      isoProductId = cfg.installation.isoProductId;
      isoSha256 = normalizedIsoSha256;
      inherit isoSha256Path;
      msdl = getExe cfg.installation.msdlPackage;
      mv = getExe' pkgs.coreutils "mv";
      rm = getExe' pkgs.coreutils "rm";
      setupWizard = getExe' setupWizard "setup-windows-vm";
      sha256sum = getExe' pkgs.coreutils "sha256sum";
      sshKeygen = getExe' pkgs.openssh "ssh-keygen";
    }
  );
in
{
  environment.systemPackages = [
    setupWizard
    windowsVmCli
  ];

  security.sudo.extraRules = map (operator: {
    users = [ operator ];
    commands = [
      {
        command = windowsControlExecutable;
        options = [
          "NOPASSWD"
          "NOSETENV"
        ];
      }
    ];
  }) workstation.operators;
}
