// Brightness popup (BarPopup.qml) under the bar's brightness item:
//
//   Brightness ───────────────────────
//   ·ic·[■■■■■■■■■■■■■■■·········]·60%·   ← click or drag the track, scroll
//
//    Lock, screens off      right-click
//
// The track fills whole cells, like the mixer's (VolumeSlider.qml). The bar
// owns the level and applies it (`brightnessctl`), so the bar item and this
// stay in step.
import QtQuick

BarPopup {
    id: popup

    cols: 34
    layerName: "quickshell-brightness"

    // Backlight %, set by the bar.
    property int value: 0
    property int glyph: 0
    // A new level, 1..100: the bar applies it.
    signal picked(int value)
    signal lockRequested

    // ·ic·[track]·100%·
    readonly property int trackCols: cols - 4 - 6

    function pick(fraction) {
        picked(Math.max(1, Math.min(100, Math.round(fraction * 100))));
    }

    Column {
        width: popup.cols * Theme.cellW
        spacing: Theme.cellH // one blank row between items

        CellText {
            text: "Brightness " + "─".repeat(popup.cols - 11)
            color: Theme.muted
        }

        Item {
            width: parent.width
            height: Theme.cellH

            MouseArea {
                anchors.fill: parent
                onWheel: event => popup.picked(Math.max(1, Math.min(100, popup.value + Math.sign(event.angleDelta.y) * 2)))
            }

            Text {
                x: Theme.cellW
                width: 2 * Theme.cellW
                height: Theme.cellH
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: popup.glyph ? String.fromCodePoint(popup.glyph) : ""
                color: Theme.fg
                font.family: "Symbols Nerd Font Mono"
                font.pixelSize: 14
            }

            Rectangle {
                x: 4 * Theme.cellW
                width: popup.trackCols * Theme.cellW
                height: Theme.cellH
                color: Theme.bg2

                Rectangle {
                    width: Math.round(popup.value / 100 * popup.trackCols) * Theme.cellW
                    height: parent.height
                    color: Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    onPressed: mouse => popup.pick(mouse.x / width)
                    onPositionChanged: mouse => {
                        if (pressed)
                            popup.pick(mouse.x / width);
                    }
                    onWheel: event => popup.picked(Math.max(1, Math.min(100, popup.value + Math.sign(event.angleDelta.y) * 2)))
                }
            }

            CellText {
                x: (popup.cols - 5) * Theme.cellW
                text: `${popup.value}%`.padStart(4)
            }
        }

        Item {
            x: Theme.cellW
            width: (popup.cols - 2) * Theme.cellW
            height: Theme.cellH

            CellText {
                x: Theme.cellW
                text: "Lock, screens off"
            }
            CellText {
                x: parent.width - 12 * Theme.cellW
                text: "right-click"
                color: Theme.muted
            }
            MouseArea {
                anchors.fill: parent
                onClicked: popup.lockRequested()
            }
        }
    }
}
