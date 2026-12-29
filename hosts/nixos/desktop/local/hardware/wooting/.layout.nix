{ pkgs, workProfile }:
let
  inherit (pkgs) lib;
  # These native ANSI coordinates do not represent independent visible switches.
  auxiliaryPositions = {
    "1:13" = true;
    "3:14" = true;
    "4:1" = true;
    "4:12" = true;
    "4:13" = true;
    "5:3" = true;
    "5:4" = true;
    "5:8" = true;
    "5:9" = true;
  };
  widths = {
    "1:14" = 2;
    "2:0" = 1.5;
    "2:14" = 1.5;
    "3:0" = 1.75;
    "3:12" = 2.25;
    "4:0" = 2.25;
    "4:14" = 2.75;
    "5:0" = 1.25;
    "5:1" = 1.25;
    "5:2" = 1.25;
    "5:6" = 6.25;
    "5:10" = 1.25;
    "5:11" = 1.25;
    "5:12" = 1.25;
  };
  labelRange =
    first: keyLabels:
    builtins.listToAttrs (
      lib.imap0 (offset: value: {
        name = toString (first + offset);
        inherit value;
      }) keyLabels
    );
  labels =
    labelRange 1 (lib.stringToCharacters "ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    // labelRange 27 (lib.stringToCharacters "1234567890")
    // labelRange 37 [
      "Enter"
      "Esc"
      "Backspace"
      "Tab"
      "Space"
      "- _"
      "= +"
      "[ {"
      "] }"
      "\\ |"
    ]
    // labelRange 48 [
      "; :"
      "' \""
      "` ~"
      ", <"
      ". >"
      "/ ?"
      "Caps Lock"
    ]
    // labelRange 55 (map (number: "F${toString number}") (lib.range 1 12))
    // labelRange 67 [
      "Print"
      "Scroll Lock"
      "Pause"
      "Insert"
      "Home"
      "PgUp"
      "Delete"
      "End"
      "PgDn"
      "→"
      "←"
      "↓"
      "↑"
    ]
    // labelRange 99 [
      "Control"
      "Shift"
      "Option"
      "Command"
      "Control"
      "Shift"
      "Option"
      "Command"
    ]
    // {
      "107" = "F13";
    }
    // labelRange 192 [
      "Next"
      "Previous"
      "Play / Pause"
      "Mute"
      "Volume +"
      "Volume −"
    ]
    // {
      "206" = "Stop";
    }
    // labelRange 224 [
      "Light +"
      "Light −"
    ]
    // labelRange 226 [
      "Profile 2"
      "Profile 3"
      "Profile 4"
      "Profile 1"
    ]
    // labelRange 230 [
      "Mode"
      "Fn"
    ];
  coordinate = row: column: "${toString row}:${toString column}";
  layerMap =
    entries:
    builtins.listToAttrs (
      map (entry: {
        name = coordinate entry.index.rowNr entry.index.colNr;
        inherit (entry) value;
      }) entries
    );
  mainLayer = layerMap (builtins.elemAt workProfile.remap 0);
  fnLayer = layerMap (builtins.elemAt workProfile.remap 1);
  label = value: lib.escapeXML (labels.${toString value} or "Code ${toString value}");
  key =
    row: column:
    let
      position = coordinate row column;
      main = mainLayer.${position};
      fn = fnLayer.${position} or main;
      width = widths.${position} or 1;
      class = if fn == main then "key" else "key remapped";
    in
    ''
      <div class="${class}" style="--units: ${toString width}">
        <span class="main">${label main}</span>
        <span class="fn">${label fn}</span>
      </div>
    '';
  renderRow =
    row:
    let
      columns = builtins.filter (
        column:
        let
          position = coordinate row column;
        in
        builtins.hasAttr position mainLayer && !(auxiliaryPositions.${position} or false)
      ) (lib.range 0 16);
    in
    ''
      <div class="row">
        ${lib.concatMapStrings (key row) columns}
      </div>
    '';
  rows = lib.concatMapStrings renderRow (lib.range 0 5);
in
pkgs.writeText "wooting-layout.html" (
  builtins.replaceStrings [ "@profile@" "@keyRows@" ] [ (lib.escapeXML workProfile.name) rows ] (
    builtins.readFile ./layout.html.in
  )
)
