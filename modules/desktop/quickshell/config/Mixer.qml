// Volume mixer: a popup under the bar's volume item (output) or mic item
// (input, `input: true`). Everything comes from Quickshell's Pipewire
// service, which tracks every device and app stream; this file only draws it.
//
//   Output ──────────────────────────────────────    Input ───────────────…
//
//    Speakers (the default: inverted)                 Wireless mic
//
//    HDMI          ← click to make it the default     Webcam
//
//   ·ic·Speakers····[■■■■■■■■■■····]·50%·            ·ic·Microphone·[■■■■]·
//
//   Apps ────────────────────────────────────────    Apps recording ──────…
//   ·ic·Spotify·····[■■■■■■■■■■■■■■]·100%·          (apps using the mic)
//
// It closes on Escape or a click outside it (the bar's click catcher).
//
// It's a layer-shell window, not an xdg popup: niri cancels a popup's grab
// whenever another layer surface maps (a notification, the screenshot UI),
// which left the popup on screen with no way to close it.
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Wayland

PanelWindow {
    id: mixer

    // Input (microphones, recording apps) rather than output.
    property bool input: false
    // Set by the bar: whether it should be on screen.
    property bool open: false
    // Escape pressed: the bar should close it.
    signal dismissed
    // Top-left corner on the screen, set by the bar.
    property int posX: 0
    property int posY: 0

    // Same backdrop as the bar and launcher.
    property real backdropOpacity: 0.95
    property int spacer: 1
    property int fade: 3
    readonly property int margin: spacer + fade

    readonly property int cols: 64 // content width in cells

    // ---- Pipewire nodes ----
    readonly property var nodes: Pipewire.nodes.values
    // Quickshell's own level meters show up as recording streams: hide them.
    function isOwn(node) {
        return /quickshell/i.test(node.properties?.["application.name"] ?? node.name ?? "");
    }
    readonly property var devices: nodes.filter(n => n.type === (input ? PwNodeType.AudioSource : PwNodeType.AudioSink))
    readonly property var apps: nodes.filter(n => n.type === (input ? PwNodeType.AudioInStream : PwNodeType.AudioOutStream) && !isOwn(n))
    readonly property var defaultDevice: input ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink

    function makeDefault(node) {
        if (input)
            Pipewire.preferredDefaultAudioSource = node;
        else
            Pipewire.preferredDefaultAudioSink = node;
    }

    // Keeps the shown nodes' volume and mute state live.
    PwObjectTracker {
        objects: mixer.devices.concat(mixer.apps)
    }

    function deviceName(node) {
        return node.description || node.nickname || node.name;
    }
    function appName(node) {
        const p = node.properties ?? {};
        return p["application.name"] || node.description || node.name;
    }
    function appIcon(node) {
        const p = node.properties ?? {};
        const name = p["application.icon-name"] || DesktopEntries.heuristicLookup(appName(node))?.icon || "";
        return name ? Quickshell.iconPath(name, true) : "";
    }

    // ---- window ----
    implicitWidth: (cols + 2 * margin) * Theme.cellW
    implicitHeight: content.height + 2 * margin * Theme.cellH
    color: "transparent"
    visible: open
    anchors {
        top: true
        left: true
    }
    margins {
        top: mixer.posY
        left: mixer.posX
    }
    exclusionMode: ExclusionMode.Ignore
    // Above the bar's click catcher (Top); the keyboard, for Escape.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-mixer"

    onVisibleChanged: {
        if (visible)
            backdrop.requestPaint();
    }

    DitherPanel {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, mixer.backdropOpacity)
        fadeCols: mixer.fade
        fadeRows: mixer.fade
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: mixer.dismissed()
    }

    // Section header: "Title ─────…" across the content width.
    component Header: CellText {
        property string title
        text: title + " " + "─".repeat(Math.max(0, mixer.cols - title.length - 1))
        color: Theme.muted
    }

    // A device to pick as the default: inverted when it is.
    component DeviceRow: Rectangle {
        id: deviceRow

        required property var modelData
        readonly property bool selected: modelData === mixer.defaultDevice

        x: Theme.cellW
        width: (mixer.cols - 2) * Theme.cellW
        height: Theme.cellH
        color: selected ? Theme.accent : "transparent"

        Text {
            x: Theme.cellW
            width: parent.width - 2 * Theme.cellW
            height: Theme.cellH
            text: mixer.deviceName(deviceRow.modelData)
            color: deviceRow.selected ? Theme.bg : Theme.fg
            elide: Text.ElideRight
            font.family: Theme.cellFont
            font.pixelSize: Theme.cellH
            renderType: Text.NativeRendering
        }

        MouseArea {
            anchors.fill: parent
            onClicked: mixer.makeDefault(deviceRow.modelData)
        }
    }

    Column {
        id: content

        x: mixer.margin * Theme.cellW
        y: mixer.margin * Theme.cellH
        width: mixer.cols * Theme.cellW
        spacing: Theme.cellH // one blank row between items

        Header {
            title: mixer.input ? "Input" : "Output"
        }
        Repeater {
            model: mixer.devices
            DeviceRow {}
        }
        VolumeSlider {
            metering: mixer.visible
            width: parent.width
            visible: mixer.defaultDevice !== null
            node: mixer.defaultDevice
            label: mixer.input ? "Microphone" : "Speakers"
            glyph: mixer.input ? 0xF036C : 0xF057E // md-microphone, md-volume_high
        }

        Header {
            title: mixer.input ? "Apps recording" : "Apps"
        }
        Repeater {
            model: mixer.apps
            VolumeSlider {
                required property var modelData
                metering: mixer.visible
                width: content.width
                node: modelData
                label: mixer.appName(modelData)
                iconSource: mixer.appIcon(modelData)
            }
        }
        CellText {
            x: Theme.cellW
            visible: mixer.apps.length === 0
            text: mixer.input ? "Nothing recording" : "Nothing playing"
            color: Theme.muted
        }
    }
}
