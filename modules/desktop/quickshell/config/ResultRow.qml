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

    width: parent.width
    height: launcher.rowHeight
    radius: 8
    color: rank === launcher.selected ? Theme.bg2 : "transparent"

    Item {
        id: iconBox

        width: 32
        height: 32
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter

        IconImage {
            id: icon
            anchors.fill: parent
            source: resultRow.isSwatch ? "" : launcher.iconSource(resultRow.iconSpec)
            visible: status === Image.Ready
            asynchronous: true
        }

        // Theme rows: four colour swatches
        ClippingRectangle {
            anchors.fill: parent
            visible: resultRow.isSwatch
            radius: 8
            color: "transparent"

            Grid {
                columns: 2

                Repeater {
                    model: resultRow.isSwatch ? resultRow.iconSpec.slice("colors:".length).split(",") : []

                    Rectangle {
                        required property string modelData
                        width: 16
                        height: 16
                        color: modelData
                    }
                }
            }
        }

        // No icon: first letter of the title
        Rectangle {
            anchors.fill: parent
            visible: !icon.visible && !resultRow.isSwatch
            radius: 8
            color: Theme.bg1

            Text {
                anchors.centerIn: parent
                text: (resultRow.row.title ?? "?").charAt(0).toUpperCase()
                color: Theme.accent
                font.family: Theme.font
                font.pixelSize: 16
                font.bold: true
            }
        }
    }

    Column {
        anchors.left: iconBox.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter

        Text {
            width: parent.width
            text: resultRow.row.title ?? ""
            color: Theme.fg
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 15
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: resultRow.row.subtitle ?? ""
            color: Theme.muted
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 12
        }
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
