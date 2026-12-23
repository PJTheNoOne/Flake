// One bar item on the 9×16 grid: an optional icon (a Nerd Font glyph,
// 16×16 in a 2-cell slot) and optional text, with one blank cell either
// side, so a filled item looks like the launcher's current tab.
//
//   ·ic·text·      ic = 2 cells, · = 1 blank cell
//   ·ictext·       compact: no blank cell between icon and text (the
//                  icon's 2-cell slot already leaves a pixel either side)
//
// Emphasis is by inversion (docs/rice-design.md): `inverted` fills it with
// the accent, `alert` with alertColor (red unless set), text in the
// background colour. Otherwise it is clear on the bar's backdrop.
import QtQuick

Rectangle {
    id: item

    property int glyph: 0 // Nerd Font codepoint; 0 = no icon
    property string text: ""
    property color textColor: Theme.fg
    property color glyphColor: textColor
    property bool inverted: false
    property bool alert: false
    property bool compact: false
    property color alertColor: Theme.red

    // button is Qt.LeftButton, Qt.RightButton or Qt.MiddleButton
    signal clicked(int button)
    // whole wheel notches: positive = up
    signal scrolled(int steps)

    readonly property bool filled: inverted || alert
    readonly property color ink: filled ? Theme.bg : textColor
    readonly property int textCols: Array.from(text).length
    readonly property int iconGap: glyph && textCols && !compact ? 1 : 0

    width: (1 + (glyph ? 2 : 0) + iconGap + textCols + 1) * Theme.cellW
    height: Theme.cellH
    color: alert ? alertColor : inverted ? Theme.accent : "transparent"

    Text {
        x: Theme.cellW
        width: 2 * Theme.cellW
        height: Theme.cellH
        visible: item.glyph !== 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: item.glyph ? String.fromCodePoint(item.glyph) : ""
        color: item.filled ? Theme.bg : item.glyphColor
        font.family: "Symbols Nerd Font Mono"
        font.pixelSize: 14
    }

    Text {
        x: (1 + (item.glyph ? 2 + item.iconGap : 0)) * Theme.cellW
        width: item.textCols * Theme.cellW
        height: Theme.cellH
        text: item.text
        color: item.ink
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }

    MouseArea {
        property real wheel: 0

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => item.clicked(mouse.button)
        onWheel: event => {
            wheel += event.angleDelta.y;
            const steps = Math.trunc(wheel / 120);
            if (steps !== 0) {
                wheel -= steps * 120;
                item.scrolled(steps);
            }
        }
    }
}
