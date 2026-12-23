// A popup under a bar item (Tailscale menu, brightness), built like the
// mixers: a layer-shell window on the shared dithered backdrop
// (docs/rice-design.md), `cols` cells wide, as tall as its contents. It
// closes on Escape, or when the bar sets `open` false (a click outside it,
// or on its item again).
//
// It's a layer-shell window, not an xdg popup: niri cancels a popup's grab
// whenever another layer surface maps (a notification, the screenshot UI).
//
// Contents go inside it and are placed at the backdrop's margin.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: popup

    // Set by the bar: whether it should be on screen.
    property bool open: false
    // Escape pressed: the bar should close it.
    signal dismissed
    // Top-left corner on the screen, set by the bar.
    property int posX: 0
    property int posY: 0
    // Content width in cells.
    property int cols: 40
    property string layerName: "quickshell-popup"

    // Same backdrop as the bar, launcher and mixers.
    property real backdropOpacity: 0.95
    property int spacer: 1
    property int fade: 3
    readonly property int margin: spacer + fade

    // Rows that fit below posY inside the margins, for contents that scroll.
    readonly property int maxRows: Math.max(4, Math.floor(((screen?.height ?? 1080) - posY) / Theme.cellH) - 2 * margin)

    default property alias content: body.data

    // Done typing in a text box: give the keyboard back, so Escape closes.
    function releaseFocus() {
        keys.forceActiveFocus();
    }

    implicitWidth: (cols + 2 * margin) * Theme.cellW
    implicitHeight: Math.ceil(body.childrenRect.height / Theme.cellH) * Theme.cellH + 2 * margin * Theme.cellH
    color: "transparent"
    visible: open
    anchors {
        top: true
        left: true
    }
    margins {
        top: popup.posY
        left: popup.posX
    }
    exclusionMode: ExclusionMode.Ignore
    // Above the bar's click catcher (Top); the keyboard, for Escape.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: popup.layerName

    onVisibleChanged: {
        if (visible) {
            backdrop.requestPaint();
            keys.forceActiveFocus();
        }
    }

    DitherPanel {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, popup.backdropOpacity)
        fadeCols: popup.fade
        fadeRows: popup.fade
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.dismissed()
    }

    Item {
        id: body
        x: popup.margin * Theme.cellW
        y: popup.margin * Theme.cellH
        width: popup.cols * Theme.cellW
    }
}
