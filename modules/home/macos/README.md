# macOS configuration

The Mac configuration has two owners. The nix-darwin `macos` module owns
machine policy and typed user defaults. The Home Manager `macos` module owns
packages and user commands that depend on the Home Manager generation.

Apply the combined configuration with `darwin-rebuild`. A standalone Home
Manager switch cannot apply Software Update policy or the typed system
defaults.

## Preferences

`macos.preferences` is the nix-darwin interface. Its defaults provide immediate
screen locking, automatic macOS updates, keyboard navigation, a development
oriented Finder, tap-to-click, two-finger secondary click, safe Safari download
handling, and a conventional screenshot directory.

`motion` accepts:

- `normal`, which leaves Reduce Motion and animation timings alone;
- `reduced`, which uses Apple's supported Reduce Motion preference;
- `instant`, which enables Reduce Motion and sets every current typed
  nix-darwin animation timing to its minimum or disabled value.

Apple does not expose a zero-duration native Spaces transition. Reduce Motion
changes the horizontal slide to Apple's reduced presentation, which may still
be a short cross-fade. The optional `instantPrivateDefaults` setting also
disables Finder animations and current Dock app-launcher transitions through
private defaults. Check those private settings after every major macOS update.
For genuinely instant workspace switching, use AeroSpace workspaces instead of
native Spaces.

`customUserPreferences` and `customSystemPreferences` are escape hatches for
settings that nix-darwin does not type. Keep them small. A typed option is
preferable because it validates values and records which process owns the
preference.

Each activation removes obsolete defaults formerly written by the Home
Manager preference files. Removing a default from Nix does not remove it from
the macOS preference database, which is why this cleanup is explicit.

## Commands

`macos.commandProfile = "native-first"` keeps the macOS command behavior for
shared names such as `ls`, `sed`, and `tar`. GNU packages remain installed.
Common GNU commands have explicit names such as `gls`, `gsed`, `gstat`, and
`gtar`. Use `gnu-first` only for a shell environment whose scripts assume GNU
behavior for unprefixed commands.

## Applications

### Mouse and trackpad scrolling

The desktop compositor uses classic mouse-wheel direction and natural
touchpad direction. macOS keeps its Natural Scrolling preference enabled for
trackpads. `programs.classicMouseScroll.enable` adds a GUI launch agent that
corrects the vertical direction of recognized physical mouse wheels. Each
host applies the policy locally, so switching the mouse between hosts needs
only the normal device handoff.

After activation, open the installed **Classic Mouse Scroll** app from
Finder or Spotlight and approve its request to modify scroll events in
System Settings under Privacy & Security, Accessibility. Until then the
agent exits and launchd retries it, so scrolling changes within about ten
seconds of the grant. Confirm the same vertical wheel direction on both
hosts and natural two-finger scrolling on the Mac. Check horizontal scroll,
Shift-wheel, and the first movement after switching the mouse away and
back. If the shared app installer reports that the helper is running during
a replacement or retirement, stop its launch agent before retrying
activation.

```sh
launchctl bootout --wait "gui/$(id -u)/org.nix-community.home.classic-mouse-scroll"
```

### Mouse pointer speed

`homes/shared/local/mouse.nix` sets one pointer speed for both workstations,
without acceleration. macOS applies the "Pointer acceleration" and tracking
speed settings for mice at login, so sign out and back in after changing them.
The trackpad has its own tracking speed and keeps its acceleration.

### Accessibility indicator

macOS 27 shows the "System & App Protection Override" Live Activity while an
application uses accessibility access. `programs.quietIndicator.enable` hides
it for `programs.quietIndicator.trustedApplications`. Every other application
still shows it, and other Live Activities are unaffected.

The trusted list defaults to the applications that declare a feature with the
`accessibility` service in `macos.applicationCapabilities`. Declaring that
capability therefore also silences the indicator for the application. Set the
list explicitly to choose the bundle identifiers yourself. macOS matches the
identifier only, not the signature.

The first activation asks for access by itself. macOS requires this consent once
and offers no way to declare it without device management. It can first ask
whether Quiet Indicator may access data from other apps; allow it. Two dialogs
follow, one for Control Center's `Preferences` folder and one for the file
`com.apple.universalaccess.plist`. Choose Allow in both. After a canceled dialog,
the next login or activation that restarts the agent asks again. If the indicator
stays, open the installed **Quiet Indicator** app and grant access again. Check
the state and the messages with:

```sh
"$HOME/Applications/Home Manager Apps/Quiet Indicator.app/Contents/MacOS/quiet-indicator" --check
/usr/bin/log show --last 1h --predicate 'subsystem == "dev.ianmh.QuietIndicator"'
```

One untrusted application that is switched off in System Settings keeps the
fallback menu bar icon visible, even while that application is not running.
A trusted application that you switch on again in System Settings stays on until
the agent next starts.

Before removing the module, stop the launch agent and undo its changes while the
app is still installed:

```sh
launchctl bootout --wait gui/$(id -u)/org.nix-community.home.quiet-indicator
open -n -a "Quiet Indicator" --args --restore
```

After the log confirms the result, and before the next login, remove the module
and activate the configuration.

Without the restore step the trusted applications stay hidden and macOS shows the
fallback icon for them. The
[package guide](../../../pkgs/pkgs/by-name/qu/quiet-indicator/README.md) describes
how the app works and its limits.

### Managed app copies

Set `macos.applications.manageAll = true` to apply staged, running-aware
updates to every selected top-level app. It is off by default. Vendor certificate signatures are
preserved; ad-hoc/unsigned inputs use an explicitly enrolled persistent local
Code Signing identity. Unchanged copies remain untouched. These policies never
grant privacy permissions.

`macos.applications` keeps copied Home Manager apps as the canonical Launch
Services registrations. It runs after `copyApps` and before launch agents start.
It unregisters competing top-level Nix-store bundles with the same identifiers,
preserves unrelated installations, and archives confirmed legacy store symlinks
with a recovery journal under
`$XDG_STATE_HOME/macos-applications/recovery.noindex/`.

The `chatgpt` command opens the copied app through Launch Services, reusing its
running instance. The `code` command executes the copied bundle's original CLI,
preserving arguments, remote-terminal IPC, exit status, and `--wait`. AeroSpace's
launch agent also starts its copied bundle; its separate IPC CLI stays unchanged.
The ChatGPT wrapper matches the package's command spelling so it replaces the
original on case-insensitive stores; lowercase access is retained on both kinds
of filesystem.

Run `hm-macos-applications --check` to verify registrations or add `--dry-run`
to preview repairs without modifying state. A plain invocation reconciles them.
macOS may retain unregistered store paths as launch-disabled records; these are
excluded only when the native registry explicitly marks them disabled. The
command does not reset Spotlight or the Launch Services database.

Spotlight Settings shortcuts are separate from app installations. Use
Command-Space, then Command-1 for Applications browse mode. Showing `.app`
extensions does not establish that a result is a duplicate.

## Dock

Use `{ package = config.programs.ghostty.package; }` in
`macos.dockItems.persistentApps` to select an installed GUI package. The module
reads `meta.mainDarwinApp` with `lib.getDarwinApp` and resolves the bundle inside
Home Manager's copied or linked application directory. Package entries require
an application with matching bundle metadata in `home.packages`, including
configured variants such as Spicetify or system Vencord. Missing or invalid metadata fails
evaluation. Keep `{ hmApp = "Ghostty"; }` for explicit bundle selection and
`{ app = "/System/Applications/Messages.app"; }` for system applications.

Personal package recipes own their bundle metadata. Revision-guarded repairs
under `overlays/temporary/` fill upstream omissions until the selected recipes
declare it themselves. Metadata changes do not edit an application's Info.plist
or signature.

`macos.dockItems.mode` controls reconciliation:

- `authoritative` repairs changes made outside Nix;
- `initialize` applies a changed Nix layout once and then permits manual edits.

The authoritative mode compares a normalized view of the current Dock with the
last applied state. It ignores volatile plist fields, validates every target,
and checks that `dockutil` can read the Dock before removing anything. Dry runs
print every planned command and do not read, write, or create cache files.

## Finder favorites

`macos.finderFavorites.entries` is the complete Favorites list in the Finder
sidebar: directories as absolute paths, in order. Each Home Manager activation
makes the sidebar match it. Every row that is not listed is removed, including
rows added in Finder, and the activation log names it. macOS 27 keeps AirDrop,
iCloud and Recents in other lists, which the module does not touch. Disabling
the module leaves the last list in place.

If a listed directory is missing, for example on an unmounted volume, nothing
changes. Any failure prints a warning and activation continues. macOS can refuse
to add or move Desktop or Documents. The log then names the folder and the other
entries still apply. Give the terminal that runs the activation access to that
folder in System Settings under Privacy & Security, or arrange the row in
Finder.

The module edits the list through `LSSharedFileList`, which Apple has deprecated
without a supported replacement. If a macOS release removes it, disable the
module and arrange Favorites in Finder.

## OCR capture

`macos.ocrCapture.enable` installs **OCR Capture**. Its shortcut starts the
macOS screenshot selection: drag over a region, or press Space to pick a
window. The app recognizes the text on the Mac, puts it on the clipboard, shows
a short notice and quits. If you press Escape or the selection has no text, the
clipboard does not change.

`shortcut` defaults to `cmd-shift-7` and keeps every line of the selection, which
suits code, lists and tables. For prose, `paragraphs.enable` adds
`paragraphs.shortcut`, `cmd-shift-8` by default, which joins the wrapped lines of
each paragraph. Both apply to Rift and AeroSpace, and `null` binds nothing. The
shortcuts open the copied app through Launch Services. If a window manager
started the executable directly, macOS would check the window manager's Screen
Recording permission instead of the app's.

The first use asks for Screen Recording permission for OCR Capture. Allow it in
System Settings under Privacy & Security, then press the shortcut again. With
`macos.applications.manageAll`, the app has a persistent local signature and
keeps the permission after updates. Without it, the signature is ad hoc and
macOS can ask again after an update.

The first recognition after installation or a macOS update can take up to a
minute while macOS prepares its text models. The
[package guide](../../../pkgs/pkgs/by-name/oc/ocr-capture/README.md) describes
how the app works.

## Application capability readiness

`macos.applicationCapabilities` composes feature-specific requirements from the
selected application modules. `hm-macos-readiness --check` verifies bundle
identity and reports permission state conservatively, without prompts or writes.
Explicit `--guide` and `--verify` modes support attended GUI feature tests and
private historical receipts.
