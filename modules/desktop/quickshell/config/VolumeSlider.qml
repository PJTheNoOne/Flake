// One mixer row on the 9×16 grid, for a Pipewire node (device or app):
//
//   ·ic·Label············[■■■■■■■■■■········]·100%·
//
// Click the icon or label to mute. Click or drag on the track to set the
// volume, or scroll anywhere on the row (2% a notch). The track fills whole
// cells; while sound plays, a live level runs along its bottom 2 pixel rows
// (where VGA drew its cursor, docs/rice-design.md). Muted rows are greyed.
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets

Item {
    id: row

    required property var node
    property string label: ""
    property string iconSource: "" // image URL; "" = use glyph, else the label's first letter
    property int glyph: 0          // Nerd Font codepoint
    property int labelCols: 20
    // Run the level meter only while this is true (the mixer is open).
    property bool metering: true

    readonly property var audio: node?.audio ?? null
    readonly property real volume: audio?.volume ?? 0
    readonly property bool muted: audio?.muted ?? false
    readonly property int cols: Math.floor(width / Theme.cellW)
    // ·ic·label· [track] ·100%·
    readonly property int trackCols: Math.max(4, cols - (4 + labelCols + 1) - 6)
    readonly property color ink: muted ? Theme.muted : Theme.fg

    height: Theme.cellH

    function setVolume(v) {
        if (audio)
            audio.volume = Math.max(0, Math.min(1, Math.round(v * 100) / 100));
    }

    // Some apps (Spotify) don't label their channels, and the peak monitor
    // then logs an error for every audio buffer, so those get no meter.
    readonly property bool channelsKnown: (audio?.channels ?? []).every(c => c !== PwAudioChannel.Unknown)

    PwNodePeakMonitor {
        id: peak
        node: row.node
        enabled: row.metering && row.visible && row.audio !== null && !row.muted && row.channelsKnown
    }

    MouseArea {
        anchors.fill: parent
        onWheel: event => row.setVolume(row.volume + Math.sign(event.angleDelta.y) * 0.02)
        onClicked: {
            if (row.audio)
                row.audio.muted = !row.audio.muted;
        }
    }

    // Icon, 16×16 centred in a 2-cell slot
    Item {
        x: Theme.cellW
        width: 2 * Theme.cellW
        height: Theme.cellH

        IconImage {
            id: icon
            anchors.centerIn: parent
            implicitSize: 16
            source: row.iconSource
            visible: status === Image.Ready
            opacity: row.muted ? 0.4 : 1
        }

        Text {
            anchors.fill: parent
            visible: !icon.visible
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: row.glyph ? String.fromCodePoint(row.glyph) : (row.label || "?").charAt(0).toUpperCase()
            color: row.ink
            font.family: row.glyph ? "Symbols Nerd Font Mono" : Theme.cellFont
            font.pixelSize: row.glyph ? 14 : Theme.cellH
            renderType: Text.NativeRendering
        }
    }

    Text {
        x: 4 * Theme.cellW
        width: row.labelCols * Theme.cellW
        height: Theme.cellH
        text: row.label
        color: row.ink
        elide: Text.ElideRight
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }

    Rectangle {
        id: track

        x: (4 + row.labelCols + 1) * Theme.cellW
        width: row.trackCols * Theme.cellW
        height: Theme.cellH
        color: Theme.bg2

        Rectangle {
            width: Math.round(Math.min(1, row.volume) * row.trackCols) * Theme.cellW
            height: parent.height
            color: row.muted ? Theme.muted : Theme.accent
        }

        // Live level, in whole cells, in the bottom 2 pixel rows
        Rectangle {
            y: parent.height - 2
            width: Math.round(Math.min(1, peak.peak) * row.trackCols) * Theme.cellW
            height: 2
            visible: peak.enabled
            color: Theme.green
        }

        MouseArea {
            anchors.fill: parent
            preventStealing: true
            onPressed: mouse => row.setVolume(mouse.x / width)
            onPositionChanged: mouse => {
                if (pressed)
                    row.setVolume(mouse.x / width);
            }
            onWheel: event => row.setVolume(row.volume + Math.sign(event.angleDelta.y) * 0.02)
        }
    }

    Text {
        x: (row.cols - 5) * Theme.cellW
        width: 4 * Theme.cellW
        height: Theme.cellH
        horizontalAlignment: Text.AlignRight
        text: `${Math.round(row.volume * 100)}%` // muted rows are greyed, not relabelled
        color: row.ink
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }
}
