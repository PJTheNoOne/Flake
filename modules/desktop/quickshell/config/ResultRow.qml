// One launcher result row, used as a Repeater delegate by Launcher.qml.
// `rank` is the row's index in the launcher's shownRows (0 = best match).
import QtQuick
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: resultRow

    required property var modelData
    required property int index
    readonly property var row: modelData
    property int rank: 0
    // The Launcher this row belongs to (for selection, icons and activation).
    property var launcher
    readonly property string iconSpec: row.icon ?? ""
    readonly property bool isSwatch: iconSpec.startsWith("colors:")
    readonly property bool isGlyph: iconSpec.startsWith("glyph:")

    // "glyph:<kind>" icons: a Nerd Font (Material Design) glyph per file type or
    // power action, coloured from the theme. Codepoints from Nerd Fonts' glyphnames.json.
    readonly property var glyphs: ({
            folder: [0xF024B, Theme.blue],        // md-folder
            image: [0xF021F, Theme.purple],       // md-file_image
            video: [0xF022B, Theme.red],          // md-file_video
            audio: [0xF0223, Theme.green],        // md-file_music
            pdf: [0xF0226, Theme.red],            // md-file_pdf_box
            archive: [0xF05C4, Theme.yellow],     // md-zip_box
            code: [0xF022E, Theme.cyan],          // md-file_code
            text: [0xF0219, Theme.fg],            // md-file_document
            document: [0xF022C, Theme.blue],      // md-file_word
            spreadsheet: [0xF021B, Theme.green],  // md-file_excel
            presentation: [0xF0227, Theme.orange], // md-file_powerpoint
            font: [0xF06D6, Theme.fg],            // md-format_font
            model: [0xF01A7, Theme.orange],       // md-cube_outline
            file: [0xF0214, Theme.muted],         // md-file
            // Power tab
            lock: [0xF033E, Theme.blue],          // md-lock
            sleep: [0xF04B2, Theme.purple],       // md-sleep
            hibernate: [0xF0717, Theme.cyan],     // md-snowflake
            logout: [0xF0343, Theme.yellow],      // md-logout
            reboot: [0xF0709, Theme.orange],      // md-restart
            firmware: [0xF0493, Theme.muted],     // md-cog
            power: [0xF0425, Theme.red]           // md-power
        })
    readonly property var glyph: isGlyph ? (glyphs[iconSpec.slice("glyph:".length)] ?? glyphs.file) : null

    readonly property bool isSelected: rank === launcher.selected
    readonly property string title: row.title ?? ""
    readonly property string subtitle: row.subtitle ?? ""

    // A floating segment on the 9×16 grid, one cell row tall, spanning the
    // bar less one cell each side (so it lines up inside the bar's ║ frame):
    //   1 blank cell, 2 cells of icon, 1 blank, title … subtitle, 1 blank
    //   ┌──────────────────────────────────────────┐
    //   │ ic Title                        subtitle │
    //   └──────────────────────────────────────────┘
    // The title gets the room it needs first; the subtitle, right-justified,
    // fills what is left after a 2-cell gap, and is cut short (…) to fit.
    readonly property int cols: Math.floor(parent.width / Theme.cellW) - 2
    readonly property int textCols: cols - 5
    readonly property int titleCols: Math.min(Array.from(title).length, textCols)
    readonly property int subtitleCols: Math.max(0, textCols - titleCols - 2)

    x: Theme.cellW
    width: cols * Theme.cellW
    height: launcher.rowHeight
    // Selected: inverted, like a highlighted DOS menu item. Others are
    // clear: the launcher's backdrop is behind them.
    color: isSelected ? Theme.accent : "transparent"

    Item {
        id: iconBox

        x: Theme.cellW
        width: 2 * Theme.cellW
        height: Theme.cellH

        // 16×16, centred in its 18×16 cells
        Item {
            width: 16
            height: 16
            anchors.centerIn: parent

            IconImage {
                id: icon
                anchors.fill: parent
                source: resultRow.isSwatch ? "" : launcher.iconSource(resultRow.iconSpec)
                visible: status === Image.Ready
                asynchronous: true
            }

            // File and power rows: a type glyph
            Text {
                anchors.centerIn: parent
                visible: resultRow.isGlyph
                text: resultRow.glyph ? String.fromCodePoint(resultRow.glyph[0]) : ""
                color: resultRow.isSelected ? Theme.bg : resultRow.glyph ? resultRow.glyph[1] : Theme.fg
                font.family: "Symbols Nerd Font Mono"
                font.pixelSize: 14
            }

            // Theme rows: four colour swatches, 8×8 each
            Grid {
                visible: resultRow.isSwatch
                columns: 2

                Repeater {
                    model: resultRow.isSwatch ? resultRow.iconSpec.slice("colors:".length).split(",") : []

                    Rectangle {
                        required property string modelData
                        width: 8
                        height: 8
                        color: modelData
                    }
                }
            }

            // No icon: first letter of the title
            Rectangle {
                anchors.fill: parent
                visible: !icon.visible && !resultRow.isSwatch && !resultRow.isGlyph
                color: resultRow.isSelected ? Theme.bg : Theme.bg1

                Text {
                    anchors.centerIn: parent
                    text: (resultRow.title || "?").charAt(0).toUpperCase()
                    color: Theme.accent
                    font.family: Theme.cellFont
                    font.pixelSize: Theme.cellH
                    renderType: Text.NativeRendering
                }
            }
        }
    }

    Text {
        x: 4 * Theme.cellW
        width: resultRow.titleCols * Theme.cellW
        height: Theme.cellH
        text: resultRow.title
        color: resultRow.isSelected ? Theme.bg : Theme.fg
        elide: Text.ElideRight
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }

    Text {
        x: (resultRow.cols - 1 - resultRow.subtitleCols) * Theme.cellW
        width: resultRow.subtitleCols * Theme.cellW
        height: Theme.cellH
        visible: resultRow.subtitleCols > 0 && text !== ""
        horizontalAlignment: Text.AlignRight
        text: resultRow.subtitle
        color: resultRow.isSelected ? Theme.bg1 : Theme.muted
        elide: Text.ElideRight
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        // Select on pointer movement, not on entry, so rows moving under
        // a still pointer while you type do not steal the selection.
        onPositionChanged: mouse => {
            if (launcher.pointerMoved(mapToItem(null, mouse.x, mouse.y)))
                launcher.selected = resultRow.rank;
        }
        onClicked: mouse => launcher.activate(resultRow.row, mouse.modifiers)
    }
}
