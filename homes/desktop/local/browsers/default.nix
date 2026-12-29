{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  zen = config.programs.zen-browser.package;
  zenWindowTag = "zen-main-window";
  focusZen = ''
    local window = hl.get_window("tag:${zenWindowTag}[*]")
    if window then
      hl.dispatch(hl.dsp.focus({ window = window }))
    end
  '';
  zenLauncher = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "zen-open-in-browser-workspace";
    text = ''
      # Some link launchers hand Zen a URL without a Wayland activation token.
      if [[ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        ${lib.getExe' pkgs.hyprland "hyprctl"} eval ${lib.escapeShellArg focusZen} >/dev/null 2>&1 || true
      fi
      exec ${lib.getExe' zen "zen-beta"} --name zen-beta "$@"
    '';
  };

  # Forcing the AMD iGPU and Mesa EGL together makes Gecko windows render
  # black on the NVIDIA-driven Wayland output. Use Gecko's default GPU
  # selection and keep HDR disabled to avoid WebRender tile artifacts.
  geckoAppearance = {
    "gfx.color_management.hdr" = false;
    "gfx.color_management.hdr.force_enabled" = false;
    "widget.gtk.overlay-scrollbars.enabled" = true;
    "widget.non-native-theme.scrollbar.style" = 1;
  };
in
{
  imports = [ ../../../shared/local/browsers ];

  wayland.windowManager.hyprland.settings.window_rule =
    lib.mkIf config.keyboard.macosShortcuts.enable
      [
        {
          match = {
            class = "^(zen|zen-beta|zen-twilight)$";
            # Zen gives its main window a branded title before it maps.
            title = "^(.* — )?Zen Browser$";
            float = false;
            modal = false;
          };
          workspace = config.desktop.workflow.namedWorkspaces.C;
          tag = "+${zenWindowTag}";
        }
      ];

  # Keep Zen's existing default-handler ID and desktop actions.
  xdg.dataFile."applications/zen-beta.desktop".source =
    lib.mkIf config.keyboard.macosShortcuts.enable
      (
        pkgs.runCommand "zen-beta.desktop" { nativeBuildInputs = [ pkgs.desktop-file-utils ]; } ''
          substitute ${zen}/share/applications/zen-beta.desktop "$out" \
            --replace-fail 'Exec=zen-beta --name zen-beta %U' 'Exec=${lib.getExe zenLauncher} %U'
          desktop-file-validate "$out"
        ''
      );
  # Blocky and Unbound own encrypted DNS on this host. Avoid sending a second,
  # conflicting DNS policy through each browser.
  programs.browserSuite.systemResolverPolicy.DNSOverHTTPS = {
    Enabled = false;
    Locked = true;
  };

  programs.firefox.profiles.default.settings = geckoAppearance;
  programs.zen-browser.profiles.default.settings = geckoAppearance;
  programs.chrome.package = pkgs.google-chrome.override {
    commandLineArgs = "--enable-features=WaylandWindowDecorations,OverlayScrollbar:mode/overlay";
  };

  # BookOrbit's translucent dashboard cards show moving WebRender seams over
  # the page pattern. Removing their 1px backdrop blur fixes the artifact.
  programs.zen-browser.profiles.default.userContent = lib.mkAfter ''
    @-moz-document domain("bookorbit.${config.site.network.homelabDomain}") {
      [class~="group/card"],
      [class~="group/scroller"] {
        backdrop-filter: none !important;
      }
    }
  '';
}
