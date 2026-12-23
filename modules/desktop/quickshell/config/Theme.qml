// Colours for every Quickshell surface, read live from the theme switcher:
//   ~/.config/theme-switcher/palettes.json  (all themes)
//   ~/.local/state/theme-switcher/current   (the active theme's key)
// `theme-switch` rewrites `current`, and the FileView below picks that up.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"

    // All themes from palettes.json, keyed by theme name (e.g. "tokyo-night").
    property var themes: ({})
    // Key of the active theme.
    property string current: "tokyo-night"

    // Used until palettes.json has loaded, or if it is missing.
    readonly property var fallback: ({
            name: "Tokyo Night",
            bg: "#1a1b26",
            bg1: "#24283b",
            bg2: "#292e42",
            fg: "#c0caf5",
            muted: "#565f89",
            red: "#f7768e",
            orange: "#ff9e64",
            yellow: "#e0af68",
            green: "#9ece6a",
            cyan: "#7dcfff",
            blue: "#7aa2f7",
            purple: "#bb9af7",
            accent: "#7aa2f7"
        })
    readonly property var colors: themes[current] ?? fallback

    readonly property color bg: colors.bg
    readonly property color bg1: colors.bg1
    readonly property color bg2: colors.bg2
    readonly property color fg: colors.fg
    readonly property color muted: colors.muted
    readonly property color red: colors.red
    readonly property color orange: colors.orange
    readonly property color yellow: colors.yellow
    readonly property color green: colors.green
    readonly property color cyan: colors.cyan
    readonly property color blue: colors.blue
    readonly property color purple: colors.purple
    readonly property color match: colors.cyan
    readonly property color accent: colors.accent

    readonly property string font: "Protomolecule"

    // The 9×16 cell the launcher is laid out on (docs/rice-design.md): every
    // size and position is a whole number of cells. cellFont is the IBM VGA
    // text-mode font, whose glyphs fill exactly one cell at 16px.
    readonly property string cellFont: "PxPlus IBM VGA 9x16"
    readonly property int cellW: 9
    readonly property int cellH: 16

    // theme-switch replaces `current` with a rename, which can drop a file
    // watch, so surfaces also call this when they open.
    function reload() {
        palettesFile.reload();
        currentFile.reload();
    }

    FileView {
        id: palettesFile
        path: root.configHome + "/theme-switcher/palettes.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.themes = JSON.parse(text()).themes ?? {};
            } catch (e) {
                console.warn("Theme: cannot parse palettes.json:", e);
            }
        }
    }

    FileView {
        id: currentFile
        path: root.stateHome + "/theme-switcher/current"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const key = text().trim();
            if (key)
                root.current = key;
        }
    }
}
