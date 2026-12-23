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
import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // Tabs, in Tab-key order. `remember: true` ranks recently used items
    // first; `alt: true` means Shift+Enter runs `<command> alt KEY`;
    // `cached: true` shows the last list at once and rebuilds it in the
    // background (for lists too slow to build on every open).
    readonly property var providers: [
        { id: "apps", label: "Apps", builtin: true, remember: true },
        { id: "windows", label: "Windows", command: "launcher-windows" },
        { id: "files", label: "Files", command: "launcher-files", remember: true, alt: true, cached: true },
        { id: "themes", label: "Themes", command: "launcher-themes" },
        { id: "power", label: "Power", command: "launcher-power" }
    ]

    property bool isOpen: false
    property int providerIndex: 0
    readonly property var provider: providers[providerIndex]
    // Rows from launcher-rank: [{ key, icon, title, subtitle }], best first.
    property var rows: []

    // The search bar sits at the centre of the screen and results fan out
    // from it: rank 0, 2, 4… below, rank 1, 3, 5… above, best nearest the bar.
    //
    //   #4  above, slot 1
    //   #2  above, slot 0
    //   [ search ]
    //   #1  below, slot 0
    //   #3  below, slot 1
    //
    // Layout is on the 9×16 cell grid (Theme.cellW × Theme.cellH): each
    // result is a floating segment 1 cell row tall, with 1 empty cell row
    // between segments and between the bar and the nearest segment.
    readonly property int rowHeight: Theme.cellH
    readonly property int rowGap: Theme.cellH
    readonly property int rowsPerSide: 6
    readonly property var shownRows: {
        if (showingOutput)
            return [];
        if (commandText && (forcedCommand || rows.length === 0))
            return [commandRow];
        return rows.slice(0, 2 * rowsPerSide);
    }
    readonly property var belowRows: shownRows.filter((row, rank) => rank % 2 === 0)
    readonly property var aboveRows: shownRows.filter((row, rank) => rank % 2 === 1)
    // Rank (index into shownRows) of the selected row.
    property int selected: 0

    // Backdrop behind the bar and results: the theme's background colour at
    // this opacity, so the desktop shows through (0 = invisible, 1 = opaque).
    // It reaches backdropSpacer solid cells past the bar and results on
    // every side, then dithers out over backdropFade more cells.
    readonly property real backdropOpacity: 0.95
    readonly property int backdropSpacer: 1
    readonly property int backdropFade: 3

    // ---- shell commands ----
    // On the Apps tab, text that matches no app is offered as a shell
    // command, and text starting with ">" always is ("> ls -la"). Enter runs
    // it and shows its output in place of the results; Shift+Enter runs it
    // in the background and closes the launcher.
    readonly property bool forcedCommand: provider.builtin === true && input.text.trim().startsWith(">")
    readonly property string commandText: {
        if (!provider.builtin)
            return "";
        const text = input.text.trim();
        return text.startsWith(">") ? text.slice(1).trim() : text;
    }
    readonly property var commandRow: ({
            key: commandText,
            icon: "appid:com.mitchellh.ghostty",
            title: commandText,
            subtitle: "Run in shell · Enter shows output · Shift+Enter runs in background",
            isCommand: true
        })

    // The last command run with Enter, and its output (stdout and stderr).
    property bool showingOutput: false
    property string outputCommand: ""
    property string outputText: ""
    property bool outputRunning: false
    property int outputExitCode: 0
    readonly property int maxOutputChars: 100000

    // A cached tab's list is rebuilt in the background when it's older than
    // this when the tab opens.
    readonly property int cachedListMaxAge: 30 * 1000 // ms

    // Lists are rebuilt as tabs open, so they live in the runtime dir;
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
        pointerArmed = false;
        pointerStart = Qt.point(-1, -1);
    }

    function close() {
        isOpen = false;
    }

    // The backdrop is a Canvas, which is only painted while its window is
    // on screen: repaint it each time the launcher opens.
    onIsOpenChanged: {
        if (isOpen)
            backdrop.requestPaint();
    }

    function switchTo(i) {
        providerIndex = (i + providers.length) % providers.length;
        rows = [];
        input.text = "";
        refreshList();
    }

    // ---- listing and filtering -----------------------------------------------

    // Each tab's list building and ranking (ProviderJobs.qml), in the same
    // order as `providers`.
    function jobsOf(p) {
        return providerJobs.objectAt(providers.findIndex(q => q.id === p.id));
    }

    // Rebuild the current provider's list file, then rank it. A cached
    // provider ranks its last list straight away, and rebuilds only if
    // that list is old; the new list is ranked when it's ready.
    function refreshList() {
        const jobs = jobsOf(provider);
        if (provider.builtin) {
            appsFile.setText(appsTsv());
            refilter();
        } else if (provider.cached) {
            refilter();
            if (Date.now() - jobs.listedAt > cachedListMaxAge)
                jobs.relist();
        } else {
            jobs.relist(); // ranks when done (onListed below)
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

    // Rank the current tab's list for the search text.
    function refilter() {
        if (forcedCommand)
            return; // "> command": no app search
        jobsOf(provider).rank(input.text);
    }

    // ---- acting on a row -------------------------------------------------------

    function activate(row, modifiers) {
        if (!row)
            return;
        if (row.isCommand) {
            runCommand(row.key, modifiers & Qt.ShiftModifier);
            return;
        }
        const p = provider;
        close();
        if (p.remember)
            Quickshell.execDetached(["launcher-rank", "add", storeFile(p), row.key, listFile(p)]);
        if (p.builtin)
            launchApp(row.key);
        else if (p.alt && (modifiers & Qt.ShiftModifier))
            Quickshell.execDetached([p.command, "alt", row.key]);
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

    // Run `command` with the user's shell. In the background it outlives
    // Quickshell; otherwise its output streams into the launcher, and it is
    // stopped by the next command or a Quickshell reload.
    function runCommand(command, background) {
        if (!command)
            return;
        const shell = Quickshell.env("SHELL") || "bash";
        if (background) {
            Quickshell.execDetached([shell, "-c", command]);
            close();
            return;
        }
        commandProc.running = false;
        outputCommand = command;
        outputText = "";
        outputExitCode = 0;
        outputRunning = true;
        showingOutput = true;
        // The outer sh sends the inner shell's stderr to stdout, so both
        // arrive in order.
        commandProc.command = ["sh", "-c", 'exec "$0" -c "$1" 2>&1', shell, command];
        commandProc.running = true;
    }

    // Icon-theme name, path or "appid:<id>" -> image URL ("" if none).
    function iconSource(spec) {
        if (!spec || spec.startsWith("colors:") || spec.startsWith("glyph:"))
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

    // Movement is by screen position, not rank. A row's position counts down
    // the screen from the bar: below slot n is at n, above slot n at -(n + 1).
    // So rank r sits at r / 2 if r is even and -(r + 1) / 2 if r is odd.
    function positionOf(rank) {
        return rank % 2 === 0 ? rank / 2 : -(rank + 1) / 2;
    }
    function rankAt(position) {
        return position >= 0 ? 2 * position : -2 * position - 1;
    }

    // Move the selection `delta` rows down the screen (negative: up),
    // stopping at the last row on that side.
    function move(delta) {
        let position = positionOf(selected);
        const step = Math.sign(delta);
        for (let i = 0; i < Math.abs(delta); i++) {
            if (rankAt(position + step) >= shownRows.length)
                break;
            position += step;
        }
        selected = rankAt(position);
    }

    function handleKey(event) {
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (event.key === Qt.Key_Escape)
            close();
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && ctrl)
            runCommand(input.text.trim().replace(/^>\s*/, ""), event.modifiers & Qt.ShiftModifier);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            activate(shownRows[selected], event.modifiers);
        else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J)))
            move(1);
        else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K)))
            move(-1);
        else if (event.key === Qt.Key_PageDown)
            move(2 * rowsPerSide);
        else if (event.key === Qt.Key_PageUp)
            move(-2 * rowsPerSide);
        else if (event.key === Qt.Key_Tab)
            switchTo(providerIndex + 1);
        else if (event.key === Qt.Key_Backtab)
            switchTo(providerIndex - 1);
        else
            return; // let the text field have it
        event.accepted = true;
    }

    // ---- mouse -----------------------------------------------------------------------

    // Hover only selects once the pointer has really moved since opening,
    // so a pointer that happens to sit over the box doesn't pick a row.
    property bool pointerArmed: false
    property point pointerStart: Qt.point(-1, -1)

    function pointerMoved(windowPos) {
        if (pointerArmed)
            return true;
        if (pointerStart.x < 0) {             // first event after opening: just remember it
            pointerStart = windowPos;
            return false;
        }
        const dx = windowPos.x - pointerStart.x, dy = windowPos.y - pointerStart.y;
        pointerArmed = dx * dx + dy * dy > 16; // moved more than 4px
        return pointerArmed;
    }


    onShownRowsChanged: selected = 0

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

    Instantiator {
        id: providerJobs
        model: root.providers

        delegate: ProviderJobs {
            required property var modelData
            provider: modelData
            listFile: root.listFile(modelData)
            storeFile: root.storeFile(modelData)

            // Results for a tab you've since left are dropped. (Compared by
            // id: modelData is a copy, never === to the entry in providers.)
            onRanked: rows => {
                if (root.provider.id === provider.id)
                    root.rows = rows;
            }
            onListed: {
                if (root.provider.id === provider.id)
                    root.refilter();
            }
        }
    }

    // A shell command run with Enter; its output streams into outputText.
    Process {
        id: commandProc

        stdout: SplitParser {
            onRead: line => {
                const text = root.outputText + line + "\n";
                root.outputText = text.length > root.maxOutputChars ? text.slice(-root.maxOutputChars) : text;
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.outputRunning = false;
            root.outputExitCode = exitCode;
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

        // Backdrop: one panel behind the bar and all the results, reaching
        // backdropSpacer solid cells past them on every side, then dithering
        // out (more transparent) over backdropFade cells.
        DitherPanel {
            id: backdrop

            readonly property int marginX: (root.backdropSpacer + root.backdropFade) * Theme.cellW
            readonly property int marginY: (root.backdropSpacer + root.backdropFade) * Theme.cellH

            x: search.x - marginX
            width: search.width + 2 * marginX
            y: above.y - marginY
            height: below.y + below.height - above.y + 2 * marginY
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, root.backdropOpacity)
            fadeCols: root.backdropFade
            fadeRows: root.backdropFade

            // Clicks on the backdrop must not reach the close-on-click area.
            MouseArea {
                anchors.fill: parent
            }
        }

        // Odd ranks above the bar. Listed bottom-up, so #2 is nearest.
        Column {
            id: above

            x: search.x
            width: search.width
            anchors.bottom: search.top
            bottomPadding: root.aboveRows.length ? root.rowGap : 0
            spacing: root.rowGap

            Repeater {
                model: root.aboveRows.slice().reverse()

                // Display index 0 is the farthest row from the bar.
                ResultRow {
                    launcher: root
                    rank: 2 * (root.aboveRows.length - 1 - index) + 1
                }
            }
        }

        // Search bar: a solid box framed in CP437 double lines, 3 cells tall
        // (frame, text, frame), snapped to the screen's cell grid. Its colours
        // are inverted (accent fill, background-coloured text), and the
        // current tab sits before the prompt in normal colours.
        //
        //   ╔═════════════════════════════════════════════════════╗
        //   ║  Apps > search text  >[Windows] [Files] [Themes] ... ║   (> marks the tab Tab goes to)
        //   ╚═════════════════════════════════════════════════════╝
        Rectangle {
            id: search

            readonly property int cols: Math.floor(parent.width * 0.5 / Theme.cellW)
            readonly property color ink: Theme.bg // text and frame on the inverted fill

            width: cols * Theme.cellW
            height: 3 * Theme.cellH
            x: Math.floor((parent.width - width) / 2 / Theme.cellW) * Theme.cellW
            y: Math.floor((parent.height - height) / 2 / Theme.cellH) * Theme.cellH
            color: Theme.accent

            // Clicks inside the bar must not reach the close-on-click area.
            MouseArea {
                anchors.fill: parent
            }

            CellText {
                text: "╔" + "═".repeat(Math.max(0, search.cols - 2)) + "╗"
                color: search.ink
            }
            CellText {
                y: Theme.cellH
                text: "║"
                color: search.ink
            }
            CellText {
                x: (search.cols - 1) * Theme.cellW
                y: Theme.cellH
                text: "║"
                color: search.ink
            }
            CellText {
                y: 2 * Theme.cellH
                text: "╚" + "═".repeat(Math.max(0, search.cols - 2)) + "╝"
                color: search.ink
            }

            // Current tab, from column 2: normal colours on the inverted bar,
            // one blank cell either side of the label.
            Rectangle {
                id: currentTab

                x: 2 * Theme.cellW
                y: Theme.cellH
                width: (root.provider.label.length + 2) * Theme.cellW
                height: Theme.cellH
                color: Theme.bg

                CellText {
                    x: Theme.cellW
                    text: root.provider.label
                    color: Theme.accent
                }
            }

            // Prompt, one blank cell after the current tab
            CellText {
                id: prompt
                x: currentTab.x + currentTab.width + Theme.cellW
                y: Theme.cellH
                text: ">"
                color: search.ink
            }

            TextInput {
                id: input

                x: prompt.x + 2 * Theme.cellW
                y: Theme.cellH
                width: tabs.x - x - Theme.cellW
                height: Theme.cellH
                focus: true
                color: search.ink
                selectionColor: Theme.bg
                selectedTextColor: Theme.accent
                font.family: Theme.cellFont
                font.pixelSize: Theme.cellH
                renderType: Text.NativeRendering
                clip: true

                onTextChanged: {
                    root.showingOutput = false; // editing goes back to results
                    root.refilter();
                }
                Keys.onPressed: event => root.handleKey(event)

                Text {
                    anchors.fill: parent
                    visible: !input.text
                    text: `Search ${root.provider.label.toLowerCase()}…`
                    color: Qt.rgba(search.ink.r, search.ink.g, search.ink.b, 0.55)
                    font: input.font
                    renderType: Text.NativeRendering
                }
            }

            // The other tabs, at the right end of the bar, as [Label] with a
            // blank cell between them. Click one to switch to it.
            Row {
                id: tabs

                x: (search.cols - 2) * Theme.cellW - width
                y: Theme.cellH
                spacing: 0 // each tab carries its own leading cell

                Repeater {
                    model: root.providers

                    // An Item around the text, so the click area is not laid
                    // out as one of CellText's character cells.
                    Item {
                        id: tab

                        required property var modelData
                        required property int index
                        // The tab Tab goes to: marked ">" in its leading cell,
                        // which is blank on the others, so nothing shifts.
                        readonly property bool isNext: index === (root.providerIndex + 1) % root.providers.length

                        visible: index !== root.providerIndex
                        width: tabText.width
                        height: Theme.cellH

                        CellText {
                            id: tabText
                            text: `${tab.isNext ? ">" : " "}[${tab.modelData.label}]`
                            color: search.ink
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.switchTo(tab.index)
                        }
                    }
                }
            }
        }

        // Even ranks below the bar, top-down, so #1 is nearest.
        Column {
            id: below

            x: search.x
            width: search.width
            anchors.top: search.bottom
            topPadding: root.rowGap
            spacing: root.rowGap

            Repeater {
                model: root.belowRows

                ResultRow {
                    launcher: root
                    rank: 2 * index
                }
            }

            // Output of the last shell command, in place of the results, on
            // one segment: a status line, then up to rowsPerSide * 3 lines.
            Rectangle {
                visible: root.showingOutput
                width: parent.width
                height: outputColumn.height
                color: "transparent" // the backdrop is behind it

                Column {
                    id: outputColumn

                    x: Theme.cellW
                    width: parent.width - 2 * Theme.cellW

                    Text {
                        width: parent.width
                        height: Theme.cellH
                        elide: Text.ElideRight
                        text: (root.outputRunning ? "running…" : root.outputExitCode === 0 ? "done" : `exit ${root.outputExitCode}`)
                            + "  $ " + root.outputCommand
                        color: !root.outputRunning && root.outputExitCode !== 0 ? Theme.red : Theme.muted
                        font.family: Theme.cellFont
                        font.pixelSize: Theme.cellH
                        renderType: Text.NativeRendering
                    }

                    Flickable {
                        id: outputScroll

                        width: parent.width
                        // Whole lines only, so the segment stays on the grid
                        height: Math.min(Math.ceil(outputView.implicitHeight / Theme.cellH),
                                         3 * root.rowsPerSide) * Theme.cellH
                        contentHeight: outputView.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        TextEdit {
                            id: outputView

                            width: outputScroll.width
                            readOnly: true
                            selectByMouse: true
                            activeFocusOnPress: false // keep typing in the search bar
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.WrapAnywhere
                            text: root.outputText || (root.outputRunning ? "" : "(no output)")
                            color: root.outputText ? Theme.fg : Theme.muted
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.bg
                            font.family: Theme.cellFont
                            font.pixelSize: Theme.cellH
                            renderType: Text.NativeRendering

                            // Follow the end of the output as it arrives.
                            onTextChanged: outputScroll.contentY = Math.max(0, implicitHeight - outputScroll.height)
                        }
                    }
                }
            }

            Rectangle {
                visible: root.shownRows.length === 0 && !root.showingOutput
                width: (emptyText.text.length + 2) * Theme.cellW
                height: Theme.cellH
                color: "transparent" // the backdrop is behind it

                CellText {
                    id: emptyText
                    x: Theme.cellW
                    text: input.text ? "No matches" : "Nothing here"
                    color: Theme.muted
                }
            }
        }
    }
}
