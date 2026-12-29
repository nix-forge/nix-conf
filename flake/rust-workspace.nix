# Root-owned feature helpers; package catalog and submodules stay independent.
{ pkgs }:
let
  inherit (pkgs) lib;
  # Cargo owns membership; each feature keeps its implementation beside its Nix module.
  rootManifest = fromTOML (builtins.readFile ../Cargo.toml);
  inherit (rootManifest) workspace;
  manifests = map (
    member: fromTOML (builtins.readFile (../. + "/${member}/Cargo.toml"))
  ) workspace.members;
  workspacePackages = lib.listToAttrs (
    map (manifest: lib.nameValuePair manifest.package.name manifest.package) manifests
  );
  workspaceManifests = lib.listToAttrs (
    map (manifest: lib.nameValuePair manifest.package.name manifest) manifests
  );
  memberDirectories = lib.listToAttrs (
    lib.zipListsWith (
      member: manifest: lib.nameValuePair manifest.package.name member
    ) workspace.members manifests
  );

  dependencyTables =
    manifest:
    let
      tables = scope: [
        (scope.dependencies or { })
        (scope.dev-dependencies or { })
        (scope.build-dependencies or { })
      ];
    in
    tables manifest ++ lib.concatMap tables (builtins.attrValues (manifest.target or { }));
  # A dependency is local when it, or the workspace entry it inherits, names a path.
  localDependencies =
    crate:
    lib.concatMap (
      table:
      lib.concatLists (
        lib.mapAttrsToList (
          name: declared:
          let
            spec =
              if builtins.isAttrs declared && (declared.workspace or false) then
                workspace.dependencies.${name}
              else
                declared;
            package = if builtins.isAttrs spec then spec.package or name else name;
          in
          lib.optional (builtins.isAttrs spec && spec ? path) (
            if memberDirectories ? ${package} then
              package
            else
              throw "Runtime crate '${crate}' depends on local crate '${package}', which is not a workspace member."
          )
        ) table
      )
    ) (dependencyTables workspaceManifests.${crate});
  # Member directories a crate compiles: its own and those of its local dependencies.
  memberClosure =
    crate:
    lib.sort lib.lessThan (
      map (item: memberDirectories.${item.key}) (
        builtins.genericClosure {
          startSet = [ { key = crate; } ];
          operator = item: map (key: { inherit key; }) (localDependencies item.key);
        }
      )
    );

  tool = crate: description: { inherit crate description; };
  linux = crate: description: tool crate description // { platforms = lib.platforms.linux; };
  packages = {
    nativePackageSelection = tool "native-package-selection" "Select native package builds for continuous integration";
    adaptiveIoCost = linux "adaptive-iocost" "Calculate adaptive Linux block I/O cost settings";
    libvirtControl = linux "libvirt-control" "Manage workstation libvirt networks and virtual machines";
    fontconfigAliasTools = tool "fontconfig-alias-tools" "Generate Fontconfig aliases for private-use glyphs";
    gtkCssChecker = linux "check-gtk-css" "Validate desktop stylesheets with the GTK 4 CSS parser" // {
      nativeAdapter = true;
      nativeBuildInputs = [ pkgs.pkg-config ];
      buildInputs = [ pkgs.gtk4 ];
    };
    iwdValidator =
      linux "validate-iwd-profile" "Validate iwd network profiles with the ELL settings parser"
      // {
        nativeAdapter = true;
        nativeBuildInputs = [ pkgs.pkg-config ];
        buildInputs = [ pkgs.ell ];
      };
    tuigreetCache = linux "prepare-tuigreet-cache" "Prepare the login session cache for tuigreet";
    workstationEvidence = tool "workstation-evidence" "Record workstation build and validation evidence";
    spotifyPreferences = tool "spotify-preferences" "Reconcile Spotify preferences";
    preparePalette = tool "noctalia-prepare-palette" "Convert Stylix colors to a Noctalia palette";
    workspaceDispatch = linux "workspace-dispatch" "Dispatch commands to per-workspace services";
    soularrRuntimeConfig = linux "soularr-runtime-config" "Generate Soularr runtime configuration";
    devTools = {
      description = "Enforce Git email privacy and write Jujutsu identity settings";
      crate = "nix-conf-dev-tools";
      mainProgram = "git-email-privacy";
    };
    musicApiTools = linux "music-api-tools" "Configure music library services and integrations" // {
      mainProgram = "configure-audiomuse";
    };
    heliumPreferenceDefaults = tool "helium-preference-defaults" "Apply Helium browser preference defaults";
    geckoInstallRegistry = tool "hm-reconcile-gecko-install-registry" "Associate Gecko browser installations with managed profiles";
    directoryBookmarks = tool "sync-directory-bookmarks" "Synchronize desktop file manager bookmarks";
    libreofficeSettings = tool "libreoffice-settings" "Reconcile writable LibreOffice settings";
    idleInhibitor = linux "desktop-idle-inhibitor" "Manage Wayland idle inhibition and desktop session locking";
    monitorKvm = linux "monitor-kvm" "Move a monitor's USB hub to the computer on screen" // {
      nativeAdapter = true;
    };
    bluetoothPairing = linux "disable-bluetooth-pairing" "Disable Bluetooth pairing on managed adapters";
    clipboardObserver = linux "desktop-clipboard-lock" "Observe Wayland clipboard ownership during lock handling";
    buildLinuxPackage = linux "build-linux-package" "Select native or cross compilation for Linux package builds";
    remoteRealise = tool "remote-realise" "Realize Nix derivations on a remote builder";
    dockState = tool "hm-dock-state" "Read and reconcile macOS Dock state";
    signSignalBundle = tool "sign-signal-bundle" "Sign the Signal application bundle with its entitlements";
    wallpaperTools =
      linux "desktop-wallpaper-tools" "Manage wallpaper policy, image sources, and rotation"
      // {
        mainProgram = "wallpaper-policy";
      };
    trustRetirement = linux "retire-desktop-trust-preview" "Retire the desktop certificate trust preview";
    iwdMaterialize = linux "materialize-iwd-profile" "Materialize iwd profiles from managed network settings";
    libvirtRuntimeTools =
      linux "libvirt-runtime-tools" "Render libvirt XML and Windows virtual machine seed data"
      // {
        mainProgram = "libvirt-xml";
      };
    applicationRecovery = linux "application-recovery" "Run desktop application recovery commands";
    clamavScanRegularFiles = linux "clamav-scan-regular-files" "Scan regular files with ClamAV";
    desktopStorageRuntime =
      linux "desktop-storage-runtime" "Manage desktop storage, backups, and maintenance"
      // {
        mainProgram = "desktop-storage-retire-preview";
      };
    libvirtShutdown = linux "libvirt-shutdown" "Shut down virtual machines through libvirt" // {
      nativeAdapter = true;
      nativeBuildInputs = [ pkgs.pkg-config ];
      buildInputs = [ pkgs.libvirt ];
    };
    homelabServiceProtocols =
      linux "homelab-service-protocols" "Provision book services and reconcile homelab DNS"
      // {
        mainProgram = "bootstrap-books";
      };
    actualProtocols =
      linux "actual-protocols" "Manage Actual Budget identity and credential integrations"
      // {
        mainProgram = "actual-identity";
      };
    aurralBootstrap = linux "bootstrap-aurral" "Provision an Aurral instance";
    googleDriveRuntime = linux "google-drive-runtime" "Manage Google Drive mount and synchronization operations";
    codexDesktopSupervisor = linux "codex-desktop-supervisor" "Supervise Codex Desktop and scope its tasks";
    codexPressureMonitor = linux "codex-pressure-monitor" "Monitor Codex resource pressure" // {
      nativeBuildInputs = [ pkgs.pkg-config ];
      buildInputs = [ pkgs.sqlite ];
    };
    devWorktree = tool "dev-worktree-internal" "Manage development worktrees";
    macosApplicationTools = {
      description = "Inspect and reconcile macOS application state";
      crate = "macos-application-tools";
      mainProgram = "hm-macos-applications-helper";
      nativeAdapter = true;
    };
    homelabCredentials = {
      description = "Reconcile homelab credentials with Bitwarden and sealed storage";
      crate = "homelab-credentials";
      mainProgram = "homelab-to-bitwarden";
      # Embedded with include_str! from outside the member directory.
      extraSources = [
        ../hosts/nixos/desktop/local/homelab/credentials/remote-read-sources.sh
        ../hosts/shared/local/network.json
      ];
    };
    macSource = tool "mac-source" "Export and verify source trees for remote macOS builds";
    crxToZip = tool "helium-crx-to-zip" "Convert Chromium extension archives to ZIP";
    dictationReconcile = tool "configure-voice-dictation" "Reconcile voice dictation application settings";
    wootingProfileShare = tool "wooting-profile-share" "Prepare and validate Wooting keyboard profile shares";
  };

  packageDefinitions = builtins.attrValues packages;
  internalCrates = [
    "nix-conf-legacy-numbers"
    "nix-conf-process"
  ];
  declaredCrates = map (package: package.crate) packageDefinitions ++ internalCrates;
  duplicates = lib.filter (
    crate: builtins.length (builtins.filter (other: other == crate) declaredCrates) > 1
  ) (lib.unique declaredCrates);
  unknownCrates = lib.subtractLists (builtins.attrNames workspacePackages) declaredCrates;
  missingCrates = lib.subtractLists declaredCrates (builtins.attrNames workspacePackages);
  platformsFor = package: package.platforms or (lib.platforms.linux ++ lib.platforms.darwin);
  supported =
    package: lib.meta.availableOn pkgs.stdenv.hostPlatform { meta.platforms = platformsFor package; };
  supportedDefinitions = lib.filterAttrs (_: supported) packages;
  unsupportedCrates = map (package: package.crate) (
    builtins.filter (package: !supported package) packageDefinitions
  );
  nativeAdapters = map (package: package.crate) (
    lib.filter (package: package.nativeAdapter or false) packageDefinitions
  );
  # Cargo cannot inherit lints and override only unsafe_code. Require exact parity
  # for these adapters so new common lints cannot silently leave them behind.
  nativeAdapterLints = workspace.lints // {
    rust = workspace.lints.rust // {
      unsafe_code = "deny";
    };
  };
  lintPolicyValid = builtins.all (
    manifest:
    if lib.elem manifest.package.name nativeAdapters then
      manifest.lints == nativeAdapterLints
    else
      manifest.lints.workspace or false
  ) manifests;
  sourceWith =
    members: files:
    assert lib.assertMsg lintPolicyValid
      "Root Rust members must inherit workspace lints; native adapters must match all lints except unsafe_code=deny.";
    lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions (map (member: ../. + "/${member}") members ++ files);
    };
  # The quality check formats, lints and documents every member in one build.
  source = sourceWith workspace.members (
    [
      ../Cargo.toml
      ../Cargo.lock
      ../LICENSE
      ../deny.toml
      ../clippy.toml
    ]
    ++ lib.concatMap (package: package.extraSources or [ ]) packageDefinitions
  );
  commonBuildArgs = {
    src = source;
    cargoLock.lockFile = ../Cargo.lock;
  };
  manifestFormat = pkgs.formats.toml { };
  # Each derivation installs one crate's binaries and runs that crate's tests.
  build =
    _: package:
    let
      inherit (package) crate;
      manifest = workspacePackages.${crate};
      version =
        if manifest.version.workspace or false then workspace.package.version else manifest.version;
      license =
        if manifest.license.workspace or false then workspace.package.license else manifest.license;
      members = memberClosure crate;
      # Cargo rejects a workspace that lists absent members, so each build gets
      # the root manifest narrowed to the members its source holds. Share one
      # source again only with a builder that reuses compiled dependencies
      # across crates; until then a shared source rebuilds every crate when
      # one of them changes.
      workspaceManifest = manifestFormat.generate "Cargo.toml" (
        rootManifest
        // {
          workspace = workspace // {
            inherit members;
          };
        }
      );
    in
    pkgs.rustPlatform.buildRustPackage (
      commonBuildArgs
      // {
        pname = crate;
        inherit version;
        src = sourceWith members ([ ../Cargo.lock ] ++ package.extraSources or [ ]);
        postPatch = ''
          cp ${workspaceManifest} Cargo.toml
        '';
        nativeBuildInputs = package.nativeBuildInputs or [ ];
        buildInputs = package.buildInputs or [ ];
        cargoBuildFlags = [
          "--package"
          crate
        ];
        cargoTestFlags = [
          "--package"
          crate
        ];
        meta = {
          inherit (package) description;
          homepage = "https://github.com/nix-forge/nix-conf";
          mainProgram = package.mainProgram or crate;
          license = lib.getLicenseFromSpdxIdOr license (
            throw "Unsupported SPDX license '${license}' for runtime crate '${crate}'."
          );
          platforms = platformsFor package;
        };
      }
    );
  builtPackages = lib.mapAttrs build packages;
in
assert lib.assertMsg (unknownCrates == [ ] && missingCrates == [ ] && duplicates == [ ]) (
  "Runtime registry must account for each workspace crate once."
  + " Unknown: ${lib.concatStringsSep ", " unknownCrates}."
  + " Missing: ${lib.concatStringsSep ", " missingCrates}."
  + " Duplicates: ${lib.concatStringsSep ", " duplicates}."
);
{
  inherit (workspace) members;
  inherit commonBuildArgs source unsupportedCrates;
  packages = builtPackages;
  supportedPackages = builtins.intersectAttrs supportedDefinitions builtPackages;
  buildInputs = lib.unique (
    lib.concatMap (package: package.buildInputs or [ ]) (builtins.attrValues supportedDefinitions)
  );
  nativeBuildInputs = lib.unique (
    lib.concatMap (package: package.nativeBuildInputs or [ ]) (builtins.attrValues supportedDefinitions)
  );
  version = workspace.package.version;
}
