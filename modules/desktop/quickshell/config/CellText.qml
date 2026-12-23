// A string drawn one character per 9×16 cell, so box-drawing lines
// (╔═╗ ║ ╚═╝) land on the grid and join, whatever the font's own advance.
import QtQuick

Row {
    id: cellText

    property string text
    property color color: Theme.fg

    Repeater {
        model: Array.from(cellText.text)

        Text {
            required property string modelData
            width: Theme.cellW
            height: Theme.cellH
            text: modelData
            color: cellText.color
            font.family: Theme.cellFont
            font.pixelSize: Theme.cellH
            renderType: Text.NativeRendering // crisp pixels, no smoothing
        }
    }
}
