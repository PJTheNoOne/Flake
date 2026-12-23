// Notification popups: Quickshell is the desktop's notification server
// (org.freedesktop.Notifications; it replaced mako). Popups stack in the
// top-right corner of the focused screen, newest first, on one shared
// dithered backdrop (docs/rice-design.md):
//
//   ┌──────────────────────────────────────────────┐
//   │ ic Discord                            22:41  │  header, inverted (red when critical)
//   │                                              │
//   │ Summary, wrapped to 2 lines…                 │
//   │ Body text, wrapped to 4 lines…               │  (muted)
//   │ ┌──────────────────────────────────────────┐ │
//   │ │ image (a screenshot preview, an avatar…) │ │  whole cell rows, aspect kept
//   │ └──────────────────────────────────────────┘ │
//   │ [Reply] [Mark as read]                       │  the app's actions
//   └──────────────────────────────────────────────┘
//
// Click a popup to go to what sent it: the app's own default action if it
// has one (that's how chat apps raise the right conversation), else its
// window, focused through niri. A notification with no window but an image
// file (niri's "Screenshot captured") opens the file. Right-click dismisses.
// Hovering a popup pauses its timeout. Critical ones stay until dismissed.
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    readonly property int cols: 48         // card width in cells
    readonly property int maxShown: 5
    readonly property int defaultTimeout: 6000 // ms, when the app doesn't set one
    readonly property int summaryLines: 2
    readonly property int bodyLines: 4
    readonly property int imageRows: 12    // max image height in cell rows

    // Same backdrop as the bar and launcher.
    readonly property real backdropOpacity: 0.95
    readonly property int spacer: 1
    readonly property int fade: 3
    readonly property int margin: spacer + fade

    NotificationServer {
        id: server

        keepOnReload: true
        imageSupported: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false // shown as plain text on the cell grid
        persistenceSupported: true

        onNotification: notification => notification.tracked = true
    }

    readonly property var shown: server.trackedNotifications.values.slice().reverse().slice(0, maxShown)

    // An app icon given as a file rather than an icon name. niri sends its
    // screenshot this way, so such icons are shown as the big image instead.
    function iconFile(n) {
        const icon = n.appIcon ?? "";
        return icon.startsWith("/") ? "file://" + icon : icon.startsWith("file://") ? icon : "";
    }

    // The large image: the notification's own, else a file icon.
    function imageFor(n) {
        return n.image || iconFile(n);
    }

    // Header icon URL ("" if none): a themed icon name, else the app's
    // desktop entry's icon.
    function iconFor(n) {
        const icon = iconFile(n) ? "" : (n.appIcon ?? "");
        if (icon.startsWith("image://"))
            return icon;
        const name = icon || DesktopEntries.heuristicLookup(n.desktopEntry || n.appName || "")?.icon || "";
        return name ? Quickshell.iconPath(name, true) : "";
    }

    // The image file a notification points at, if any (niri's screenshots).
    function imageFile(n) {
        const url = imageFor(n);
        return url.startsWith("file://") ? decodeURIComponent(url.slice("file://".length)) : "";
    }

    // The niri window of the app that sent `n`, matched on its desktop
    // entry or app name against window app IDs and their entries' names.
    function windowFor(n) {
        const keys = [n.desktopEntry, n.appName].filter(k => k).map(k => k.toLowerCase());
        if (!keys.length)
            return null;
        const windows = Object.values(Niri.windows);
        const matches = w => {
            const appId = (w.app_id ?? "").toLowerCase();
            const entryName = (DesktopEntries.heuristicLookup(w.app_id ?? "")?.name ?? "").toLowerCase();
            return keys.some(k => appId === k || appId.endsWith("." + k) || entryName === k);
        };
        // Prefer the most recently focused match.
        const found = windows.filter(matches).sort((a, b) =>
            (b.focus_timestamp?.secs ?? 0) - (a.focus_timestamp?.secs ?? 0)
            || (b.focus_timestamp?.nanos ?? 0) - (a.focus_timestamp?.nanos ?? 0));
        return found[0] ?? null;
    }

    function activate(n) {
        const action = n.actions.find(a => a.identifier === "default");
        if (action) {
            action.invoke();
        } else {
            const win = windowFor(n);
            const file = imageFile(n);
            if (win)
                Niri.focusWindow(win.id);
            else if (file)
                Quickshell.execDetached(["xdg-open", file]);
        }
        if (n.tracked && !n.resident)
            n.dismiss();
    }

    PanelWindow {
        id: window

        // The screen niri has focused, else the first.
        screen: {
            const output = Niri.workspaces.find(ws => ws.is_focused)?.output;
            return Quickshell.screens.find(s => s.name === output) ?? Quickshell.screens[0];
        }
        visible: root.shown.length > 0
        color: "transparent"
        anchors {
            top: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-notifications"
        implicitWidth: (root.cols + 2 * root.margin) * Theme.cellW
        implicitHeight: (Math.ceil(stack.height / Theme.cellH) + 2 * root.margin) * Theme.cellH

        onVisibleChanged: {
            if (visible)
                Theme.reload();
        }

        // One backdrop behind the whole stack.
        DitherPanel {
            anchors.fill: parent
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, root.backdropOpacity)
            fadeCols: root.fade
            fadeRows: root.fade
        }

        Column {
            id: stack

            x: root.margin * Theme.cellW
            y: root.margin * Theme.cellH
            width: root.cols * Theme.cellW
            spacing: Theme.cellH // one blank row between popups

            Repeater {
                model: root.shown

                Item {
                    id: card

                    required property var modelData
                    readonly property var n: modelData
                    readonly property bool critical: n.urgency === NotificationUrgency.Critical
                    readonly property string time: Qt.formatTime(new Date(), "HH:mm")
                    readonly property int textCols: root.cols - 2

                    width: root.cols * Theme.cellW
                    height: content.height

                    // Timeout: the app's, else the default; never for critical
                    // ones. Paused while the pointer is over the card.
                    Timer {
                        interval: card.n.expireTimeout > 0 ? card.n.expireTimeout : root.defaultTimeout
                        running: !card.critical && !hover.hovered
                        onTriggered: card.n.expire()
                    }

                    HoverHandler {
                        id: hover
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => mouse.button === Qt.RightButton ? card.n.dismiss() : root.activate(card.n)
                    }

                    Column {
                        id: content
                        width: parent.width

                        // Header: icon, app name, time; inverted.
                        Rectangle {
                            width: parent.width
                            height: Theme.cellH
                            color: card.critical ? Theme.red : Theme.accent

                            Item {
                                x: Theme.cellW
                                width: 2 * Theme.cellW
                                height: Theme.cellH

                                IconImage {
                                    id: appIcon
                                    anchors.centerIn: parent
                                    implicitSize: 16
                                    source: root.iconFor(card.n)
                                    visible: status === Image.Ready
                                }
                                Text {
                                    anchors.fill: parent
                                    visible: !appIcon.visible
                                    horizontalAlignment: Text.AlignHCenter
                                    text: (card.n.appName || "?").charAt(0).toUpperCase()
                                    color: Theme.bg
                                    font.family: Theme.cellFont
                                    font.pixelSize: Theme.cellH
                                    renderType: Text.NativeRendering
                                }
                            }

                            Text {
                                x: 4 * Theme.cellW
                                width: (root.cols - 4 - 7) * Theme.cellW
                                height: Theme.cellH
                                text: card.n.appName || "Notification"
                                color: Theme.bg
                                elide: Text.ElideRight
                                font.family: Theme.cellFont
                                font.pixelSize: Theme.cellH
                                renderType: Text.NativeRendering
                            }

                            CellText {
                                x: (root.cols - 6) * Theme.cellW
                                text: card.time
                                color: Theme.bg
                            }
                        }

                        Item {
                            width: 1
                            height: Theme.cellH
                        }

                        // Summary and body, wrapped on the cell grid.
                        Text {
                            x: Theme.cellW
                            width: card.textCols * Theme.cellW
                            visible: text !== ""
                            text: card.n.summary
                            color: Theme.fg
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: root.summaryLines
                            elide: Text.ElideRight
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Theme.cellH
                            font.family: Theme.cellFont
                            font.pixelSize: Theme.cellH
                            renderType: Text.NativeRendering
                        }
                        Text {
                            x: Theme.cellW
                            width: card.textCols * Theme.cellW
                            visible: text !== ""
                            text: card.n.body
                            color: Theme.muted
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: root.bodyLines
                            elide: Text.ElideRight
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Theme.cellH
                            font.family: Theme.cellFont
                            font.pixelSize: Theme.cellH
                            renderType: Text.NativeRendering
                        }

                        // Image (niri's screenshot preview, an avatar…): the
                        // card's text width, its height rounded down to whole
                        // cell rows, aspect kept, centred in that box.
                        Item {
                            id: imageBox

                            readonly property real aspect: image.implicitWidth > 0 ? image.implicitHeight / image.implicitWidth : 0
                            readonly property int rows: Math.min(root.imageRows, Math.max(1, Math.floor(card.textCols * Theme.cellW * aspect / Theme.cellH)))

                            x: Theme.cellW
                            width: card.textCols * Theme.cellW
                            height: (rows + 1) * Theme.cellH // a blank row above it
                            visible: image.source != "" && image.status === Image.Ready

                            Image {
                                id: image
                                y: Theme.cellH
                                width: parent.width
                                height: imageBox.rows * Theme.cellH
                                source: root.imageFor(card.n)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                                mipmap: true
                            }
                        }

                        // The app's actions, other than the default (that's
                        // the click), as [Text].
                        Item {
                            width: 1
                            height: Theme.cellH
                            visible: actionRow.visible
                        }
                        Row {
                            id: actionRow

                            x: Theme.cellW
                            spacing: Theme.cellW
                            visible: card.n.actions.some(a => a.identifier !== "default")

                            Repeater {
                                model: card.n.actions.filter(a => a.identifier !== "default")

                                Item {
                                    id: actionItem

                                    required property var modelData

                                    width: actionText.width
                                    height: Theme.cellH

                                    CellText {
                                        id: actionText
                                        text: `[${actionItem.modelData.text}]`
                                        color: Theme.fg
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            actionItem.modelData.invoke();
                                            if (card.n.tracked && !card.n.resident)
                                                card.n.dismiss();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
