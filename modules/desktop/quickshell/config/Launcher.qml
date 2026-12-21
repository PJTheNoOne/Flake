// dmenu-style launcher with one tab per provider.
//
// Open it with:  qs ipc call launcher toggle <provider id>
//
// A provider is a command with two subcommands:
//   <command> list      print one tab-separated row per item:
//                       key, icon, title, subtitle, search-text
//   <command> run KEY   act on the picked item
// The icon column is an icon-theme name, an absolute path, "appid:<id>"
// (looked up through the app's desktop entry), or "colors:#a,#b,#c,#d"
// (drawn as four swatches).
//
// QML only draws rows and runs commands: `launcher-rank` (fzf + fre) does
// all the matching and ordering. Apps are the one built-in provider, listed
// from Quickshell's own desktop-entry index rather than a script.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // Tabs, in Tab-key order. `remember: true` ranks recently used items first.
    readonly property var providers: [
        { id: "apps", label: "Apps", builtin: true, remember: true },
        { id: "windows", label: "Windows", command: "launcher-windows" },
        { id: "themes", label: "Themes", command: "launcher-themes" }
    ]

    property bool isOpen: false
    property int providerIndex: 0
    readonly property var provider: providers[providerIndex]
    // Rows currently shown: [{ key, icon, title, subtitle }], best first.
    property var rows: []

    readonly property int rowHeight: 48
    readonly property int maxRows: 8

    // Lists are rebuilt on every open, so they live in the runtime dir;
    // usage history must survive reboots, so it lives in the state dir.
    readonly property string listDir: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell-launcher"
    readonly property string storeDir: Theme.stateHome + "/quickshell-launcher"

    function listFile(p) {
        return `${listDir}/${p.id}.tsv`;
    }
    function storeFile(p) {
        return p.remember ? `${storeDir}/${p.id}.json` : "";
    }

    // ---- opening and closing ------------------------------------------------

    function indexOf(id) {
        const i = providers.findIndex(p => p.id === id);
        if (i < 0)
            console.warn(`Launcher: unknown provider "${id}"`);
        return Math.max(i, 0);
    }

    function toggle(id) {
        const i = indexOf(id);
        if (isOpen && i === providerIndex)
            close();
        else if (isOpen)
            switchTo(i);
        else
            open(i);
    }

    function open(i) {
        Theme.reload();
        switchTo(i);
        // Show on the output niri has focused; outputProc sets isOpen.
        outputProc.running = true;
    }

    function close() {
        isOpen = false;
    }

    function switchTo(i) {
        providerIndex = (i + providers.length) % providers.length;
        rows = [];
        input.text = "";
        refreshList();
    }

    // ---- listing and filtering -----------------------------------------------

    // Rebuild the current provider's list file, then filter it.
    function refreshList() {
        if (provider.builtin) {
            appsFile.setText(appsTsv());
            refilter();
        } else {
            listProc.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && "$1" list > "$2"', "sh", provider.command, listFile(provider)];
            listProc.running = true;
        }
    }

    // Desktop entries are scanned in the background on first use, so read
    // them at startup, and relist when they change (apps installed/removed).
    readonly property var desktopEntries: DesktopEntries.applications.values
    onDesktopEntriesChanged: {
        if (isOpen && provider.builtin)
            refreshList();
    }

    // The built-in apps provider's `list`.
    function appsTsv() {
        const clean = s => (s ?? "").replace(/[\t\n]/g, " ");
        return desktopEntries
            .filter(e => !e.noDisplay)
            .sort((a, b) => a.name.localeCompare(b.name))
            .map(e => [e.id, e.icon, e.name, e.genericName || e.comment,
                       [e.name, e.genericName, e.keywords.join(" "), e.id].join(" ")]
                .map(clean).join("\t"))
            .join("\n") + "\n";
    }

    // Typing faster than launcher-rank answers queues one more run, so the
    // last keystroke always gets filtered.
    function refilter() {
        if (filterProc.running)
            filterProc.stale = true;
        else
            startFilter();
    }

    function startFilter() {
        filterProc.command = ["launcher-rank", "filter", listFile(provider), input.text, storeFile(provider)];
        filterProc.running = true;
    }

    function parseRows(text) {
        return text.split("\n").filter(line => line !== "").map(line => {
            const [key, icon, title, subtitle] = line.split("\t");
            return { key, icon, title, subtitle };
        });
    }

    // ---- acting on a row -------------------------------------------------------

    function activate(row) {
        if (!row)
            return;
        const p = provider;
        close();
        if (p.remember)
            Quickshell.execDetached(["launcher-rank", "add", storeFile(p), row.key]);
        if (p.builtin)
            launchApp(row.key);
        else
            Quickshell.execDetached([p.command, "run", row.key]);
    }

    function launchApp(id) {
        const entry = DesktopEntries.byId(id);
        if (!entry)
            return;
        if (entry.runInTerminal)
            Quickshell.execDetached(["ghostty", "-e", ...entry.command]);
        else
            entry.execute();
    }

    // Icon-theme name, path or "appid:<id>" -> image URL ("" if none).
    function iconSource(spec) {
        if (!spec || spec.startsWith("colors:"))
            return "";
        if (spec.startsWith("appid:")) {
            const appId = spec.slice("appid:".length);
            spec = DesktopEntries.heuristicLookup(appId)?.icon || appId;
        }
        if (spec.startsWith("/"))
            return "file://" + spec;
        return spec ? Quickshell.iconPath(spec, true) : "";
    }

    // ---- keyboard ------------------------------------------------------------------

    function move(delta, wrap) {
        const count = list.count;
        if (count === 0)
            return;
        const next = list.currentIndex + delta;
        list.currentIndex = wrap ? (next + count) % count : Math.max(0, Math.min(count - 1, next));
    }

    function handleKey(event) {
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (event.key === Qt.Key_Escape)
            close();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            activate(rows[list.currentIndex]);
        else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J)))
            move(1, true);
        else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K)))
            move(-1, true);
        else if (event.key === Qt.Key_PageDown)
            move(maxRows, false);
        else if (event.key === Qt.Key_PageUp)
            move(-maxRows, false);
        else if (event.key === Qt.Key_Tab)
            switchTo(providerIndex + 1);
        else if (event.key === Qt.Key_Backtab)
            switchTo(providerIndex - 1);
        else
            return; // let the text field have it
        event.accepted = true;
    }

    onRowsChanged: list.currentIndex = 0

    // ---- processes and files ---------------------------------------------------------

    IpcHandler {
        target: "launcher"

        function toggle(provider: string): void {
            root.toggle(provider);
        }
        function open(provider: string): void {
            root.open(root.indexOf(provider));
        }
        function close(): void {
            root.close();
        }
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", listDir])

    // The built-in apps provider's list file.
    FileView {
        id: appsFile
        path: root.listFile(root.providers[0])
        blockWrites: true // written synchronously, so launcher-rank never reads a stale list
        printErrors: false
    }

    Process {
        id: listProc
        onExited: root.refilter()
    }

    Process {
        id: filterProc
        property bool stale: false

        stdout: StdioCollector {
            onStreamFinished: {
                if (!filterProc.stale)
                    root.rows = root.parseRows(text);
            }
        }
        onExited: {
            if (stale) {
                stale = false;
                root.startFilter();
            }
        }
    }

    Process {
        id: outputProc
        command: ["niri", "msg", "--json", "focused-output"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const name = JSON.parse(text).name;
                    const screens = Quickshell.screens;
                    for (let i = 0; i < screens.length; i++) {
                        if (screens[i].name === name)
                            window.screen = screens[i];
                    }
                } catch (e) {
                    // niri did not answer; show on whichever screen we had.
                }
                root.isOpen = true;
            }
        }
    }

    // ---- the window --------------------------------------------------------------------

    PanelWindow {
        id: window

        visible: root.isOpen
        color: "transparent"
        // Cover the whole output, so a click outside the box closes it.
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-launcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        onVisibleChanged: {
            if (visible)
                Qt.callLater(() => input.forceActiveFocus());
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            id: box

            width: 640
            height: content.implicitHeight + 2 * content.anchors.margins
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.2
            radius: 12
            color: Theme.bg
            border.color: Theme.accent
            border.width: 2

            // Clicks inside the box must not reach the close-on-click area.
            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: content

                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Provider tabs
                Row {
                    spacing: 4

                    Repeater {
                        model: root.providers

                        Rectangle {
                            id: tab

                            required property var modelData
                            required property int index
                            readonly property bool current: index === root.providerIndex

                            width: tabLabel.implicitWidth + 20
                            height: tabLabel.implicitHeight + 8
                            radius: 6
                            color: current ? Theme.bg2 : "transparent"

                            Text {
                                id: tabLabel
                                anchors.centerIn: parent
                                text: tab.modelData.label
                                color: tab.current ? Theme.accent : Theme.muted
                                font.family: Theme.font
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.switchTo(tab.index)
                            }
                        }
                    }
                }

                // Search field
                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 8
                    color: Theme.bg1

                    TextInput {
                        id: input

                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        focus: true
                        color: Theme.fg
                        selectionColor: Theme.bg2
                        selectedTextColor: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 16
                        clip: true

                        onTextChanged: root.refilter()
                        Keys.onPressed: event => root.handleKey(event)

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: !input.text
                            text: `Search ${root.provider.label.toLowerCase()}…`
                            color: Theme.muted
                            font: input.font
                        }
                    }
                }

                ListView {
                    id: list

                    width: parent.width
                    height: Math.min(count, root.maxRows) * root.rowHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    highlightMoveDuration: 0
                    model: root.rows

                    delegate: Rectangle {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property string iconSpec: modelData.icon ?? ""
                        readonly property bool isSwatch: iconSpec.startsWith("colors:")

                        width: ListView.view.width
                        height: root.rowHeight
                        radius: 8
                        color: ListView.isCurrentItem ? Theme.bg2 : "transparent"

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
                                source: row.isSwatch ? "" : root.iconSource(row.iconSpec)
                                visible: status === Image.Ready
                                asynchronous: true
                            }

                            // Theme rows: four colour swatches
                            ClippingRectangle {
                                anchors.fill: parent
                                visible: row.isSwatch
                                radius: 8
                                color: "transparent"

                                Grid {
                                    columns: 2

                                    Repeater {
                                        model: row.isSwatch ? row.iconSpec.slice("colors:".length).split(",") : []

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
                                visible: !icon.visible && !row.isSwatch
                                radius: 8
                                color: Theme.bg1

                                Text {
                                    anchors.centerIn: parent
                                    text: (row.modelData.title ?? "?").charAt(0).toUpperCase()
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
                                text: row.modelData.title ?? ""
                                color: Theme.fg
                                elide: Text.ElideRight
                                font.family: Theme.font
                                font.pixelSize: 15
                            }

                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: row.modelData.subtitle ?? ""
                                color: Theme.muted
                                elide: Text.ElideRight
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            // Select on pointer movement, not on entry, so rows
                            // scrolling under a still pointer do not steal it.
                            onPositionChanged: list.currentIndex = row.index
                            onClicked: root.activate(row.modelData)
                        }
                    }
                }

                Text {
                    visible: list.count === 0
                    text: input.text ? "No matches" : "Nothing here"
                    color: Theme.muted
                    font.family: Theme.font
                    font.pixelSize: 13
                    leftPadding: 8
                }
            }
        }
    }
}
