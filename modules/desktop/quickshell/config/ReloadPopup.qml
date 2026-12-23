// Replaces Quickshell's own "configuration reloaded" popup with one in the
// shell's style (docs/rice-design.md): a box framed in CP437 double lines,
// on the dithered backdrop, in the top-right corner of the focused screen.
//
//   ╔══════════════════════╗
//   ║  Quickshell reloaded ║     success: accent fill, gone after 1.5 s
//   ╚══════════════════════╝
//
//   ╔══════════════════════╗
//   ║  Reload failed       ║     failure: red fill, and the error below it,
//   ╚══════════════════════╝     until clicked or the next good reload
//    error text…
//    Click to dismiss
//
// A failed reload keeps the previous config running, so it's that config's
// copy of this file that shows the failure.
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property bool failed: false
    property string error: ""
    property bool shown: false

    // Same backdrop as the bar and launcher.
    readonly property real backdropOpacity: 0.95
    readonly property int spacer: 1
    readonly property int fade: 3
    readonly property int margin: spacer + fade
    readonly property int maxErrorLines: 12

    readonly property string title: failed ? "Reload failed" : "Quickshell reloaded"
    // Error lines, cut to fit the box.
    readonly property int cols: failed ? 72 : title.length + 6
    readonly property var errorLines: {
        if (!failed)
            return [];
        const width = cols - 2;
        const lines = [];
        for (const line of error.split("\n")) {
            for (let i = 0; i < Math.max(1, line.length); i += width)
                lines.push(line.slice(i, i + width));
        }
        return lines.slice(0, maxErrorLines);
    }

    Connections {
        target: Quickshell

        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup();
            root.failed = false;
            root.error = "";
            root.shown = true;
            hideTimer.restart();
        }
        function onReloadFailed(errorString) {
            Quickshell.inhibitReloadPopup();
            root.failed = true;
            root.error = errorString;
            root.shown = true;
            hideTimer.stop(); // stays until clicked
        }
    }

    Timer {
        id: hideTimer
        interval: 1500
        onTriggered: root.shown = false
    }

    PanelWindow {
        id: window

        // The screen niri has focused, else the first.
        screen: {
            const output = Niri.workspaces.find(ws => ws.is_focused)?.output;
            return Quickshell.screens.find(s => s.name === output) ?? Quickshell.screens[0];
        }
        visible: root.shown
        color: "transparent"
        anchors {
            top: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-reload"
        implicitWidth: (root.cols + 2 * root.margin) * Theme.cellW
        implicitHeight: (content.height / Theme.cellH + 2 * root.margin) * Theme.cellH

        onVisibleChanged: {
            if (visible) {
                Theme.reload();
                backdrop.requestPaint();
            }
        }

        DitherPanel {
            id: backdrop
            anchors.fill: parent
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, root.backdropOpacity)
            fadeCols: root.fade
            fadeRows: root.fade
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.shown = false
        }

        Column {
            id: content

            x: root.margin * Theme.cellW
            y: root.margin * Theme.cellH
            width: root.cols * Theme.cellW

            // The framed title box, inverted: accent, or red on failure.
            Rectangle {
                id: box

                readonly property color ink: Theme.bg

                width: parent.width
                height: 3 * Theme.cellH
                color: root.failed ? Theme.red : Theme.accent

                CellText {
                    text: "╔" + "═".repeat(root.cols - 2) + "╗"
                    color: box.ink
                }
                CellText {
                    y: Theme.cellH
                    text: "║"
                    color: box.ink
                }
                CellText {
                    x: 2 * Theme.cellW
                    y: Theme.cellH
                    text: root.title
                    color: box.ink
                }
                CellText {
                    x: (root.cols - 1) * Theme.cellW
                    y: Theme.cellH
                    text: "║"
                    color: box.ink
                }
                CellText {
                    y: 2 * Theme.cellH
                    text: "╚" + "═".repeat(root.cols - 2) + "╝"
                    color: box.ink
                }
            }

            // Failure: one blank row, the error, a blank row, the hint.
            Item {
                visible: root.failed
                width: 1
                height: Theme.cellH
            }
            Repeater {
                model: root.errorLines

                Text {
                    required property string modelData
                    x: Theme.cellW
                    height: Theme.cellH
                    text: modelData
                    color: Theme.fg
                    font.family: Theme.cellFont
                    font.pixelSize: Theme.cellH
                    renderType: Text.NativeRendering
                }
            }
            Item {
                visible: root.failed
                width: 1
                height: Theme.cellH
            }
            CellText {
                visible: root.failed
                x: Theme.cellW
                text: "Click to dismiss"
                color: Theme.muted
            }
        }
    }
}
