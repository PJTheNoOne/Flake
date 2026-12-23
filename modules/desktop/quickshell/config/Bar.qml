// Status bar: one cell row across the top of every screen, on the shared
// dithered backdrop (docs/rice-design.md). It stays hidden while you work
// and shows while niri's overview is open, while the launcher is open,
// while the pointer is at the top edge of the screen (until it leaves the
// bar), or while pinned:
//
//   qs ipc call bar toggle     pin it on screen / let it hide again
//
// The windows stay mapped all the time and hiding only fades their
// contents, so showing is instant: no new surface, and the dithered
// backdrop is painted once, not per show. While hidden, a window takes
// input only in its top pixel row, which is what notices the pointer at
// the edge.
//
//   ☕  1 ic ic  [2 ic]  [3]  Window title   Tue 22 Dec  14:05   ic ic  vol  mic  net  bt  cpu  mem  temp
//   keep-awake, workspaces    active window  clock (centred)     tray   status items
//
// Mouse: click a workspace to focus it, or one of its window icons to
// focus that window. Volume and mic: scroll to change, right-click to
// mute, click for the mixer (Mixer.qml). Network: click for nmtui.
// Bluetooth: click for bluetui, right-click to turn it on/off. Coffee cup: click to keep the machine
// awake (blocks hypridle's lock and suspend). Tray: click, right-click for
// its menu, middle-click, scroll.
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: bar

    property bool pinned: false
    // Set by shell.qml from the launcher.
    property bool launcherOpen: false
    // Shown on every screen
    readonly property bool shown: Niri.overviewOpen || launcherOpen || pinned || openMixer !== ""
    // The open mixer popup, as "<screen>:output" or "<screen>:input"; "" if none.
    property string openMixer: ""
    // Name of the screen whose bar the pointer revealed, "" if none.
    property string hoverScreen: ""
    // How long the bar stays after the pointer leaves it.
    readonly property int hoverLinger: 400 // ms

    // Backdrop, as in the launcher: theme background at this opacity, one
    // solid spacer cell past the row, then a dither over `fade` cells.
    readonly property real backdropOpacity: 0.95
    readonly property int spacer: 1
    readonly property int fade: 3

    // Nerd Font (Material Design) codepoints, from Nerd Fonts' glyphnames.json.
    readonly property var glyphs: ({
            volumeHigh: 0xF057E, volumeMedium: 0xF0580, volumeLow: 0xF057F, volumeOff: 0xF0581,
            mic: 0xF036C, micOff: 0xF036D,
            ethernet: 0xF0200, wifi: 0xF05A9, offline: 0xF0318,
            bluetooth: 0xF00AF, bluetoothConnected: 0xF00B1, bluetoothOff: 0xF00B2,
            cpu: 0xF0EE0, memory: 0xF035B, temperature: 0xF050F,
            brightness: 0xF00DF,
            battery: 0xF0079, batteryCharging: 0xF0084,
            awake: 0xF0176, sleepy: 0xF06CA
        })

    // A mixer popup holds the keyboard, so close it when the launcher
    // opens, or the launcher can't be typed in.
    onLauncherOpenChanged: {
        if (launcherOpen)
            openMixer = "";
    }
    onShownChanged: {
        if (shown)
            Theme.reload(); // theme-switch's rename can drop the file watch
    }
    onHoverScreenChanged: {
        if (hoverScreen !== "")
            Theme.reload();
    }

    IpcHandler {
        target: "bar"

        function toggle(): void {
            bar.pinned = !bar.pinned;
        }
        function show(): void {
            bar.pinned = true;
        }
        function hide(): void {
            bar.pinned = false;
        }
        // Open or close the output (speakers) or input (mic) mixer on the
        // focused screen: `qs ipc call bar mixer output|input`.
        function mixer(kind: string): void {
            const focused = Niri.workspaces.find(ws => ws.is_focused)?.output ?? Quickshell.screens[0]?.name ?? "";
            bar.toggleMixer(focused, kind === "input" ? "input" : "output");
        }
    }

    // ---- shared state -------------------------------------------------------

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Default speaker and microphone. The tracker keeps their volume and
    // mute state live.
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker {
        objects: [bar.sink, bar.source].filter(node => node)
    }

    function changeVolume(node, steps) {
        if (node?.audio)
            node.audio.volume = Math.max(0, Math.min(1, node.audio.volume + steps * 0.01));
    }
    function toggleMute(node) {
        if (node?.audio)
            node.audio.muted = !node.audio.muted;
    }
    // kind: "output" or "input". Opening one closes the other.
    function toggleMixer(screenName, kind) {
        const key = `${screenName}:${kind}`;
        openMixer = openMixer === key ? "" : key;
    }

    // Icon URL for a window's app ID ("" if none), via its desktop entry.
    function appIcon(appId) {
        const name = DesktopEntries.heuristicLookup(appId ?? "")?.icon || appId || "";
        return name ? Quickshell.iconPath(name, true) : "";
    }

    // The connected wired or Wi-Fi device, if any.
    readonly property var netDevices: Networking.devices.values
    readonly property var wired: netDevices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifi: netDevices.find(d => d.type === DeviceType.Wifi && d.connected) ?? null
    readonly property var wifiNetwork: wifi ? (wifi.networks.values.find(n => n.connected) ?? null) : null

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property int btConnected: btAdapter ? btAdapter.devices.values.filter(d => d.connected).length : 0

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.isLaptopBattery ?? false
    readonly property int batteryPercent: !hasBattery ? 0 : Math.round(battery.percentage > 1 ? battery.percentage : battery.percentage * 100)
    readonly property bool batteryCharging: hasBattery && (battery.state === UPowerDeviceState.Charging
                                                          || battery.state === UPowerDeviceState.FullyCharged
                                                          || battery.state === UPowerDeviceState.PendingCharge)

    // CPU %, memory %, CPU temperature (°C) and backlight % (-1: none),
    // sampled every 2 s. It runs all the time (a few reads of /proc and
    // /sys), so the numbers are current the moment the bar shows.
    property int cpu: 0
    property int memory: 0
    property int temperature: 0
    property int brightness: -1

    Process {
        running: true
        command: ["sh", "-c", `
            # CPU temperature sensors, the hottest of which is shown. On AMD
            # that's the core dies (Tccd1, Tccd2...), as btop shows: Tctl,
            # temp1, is a fan-control value that reads ~10 °C high. Without
            # CCD sensors, temp1 (Tctl, or Intel's package temperature).
            temps=""
            for h in /sys/class/hwmon/hwmon*; do
                case "$(cat "$h/name" 2>/dev/null)" in
                    k10temp|zenpower|coretemp|cpu_thermal)
                        for l in "$h"/temp*_label; do
                            case "$(cat "$l" 2>/dev/null)" in
                                Tccd*) temps="$temps $(echo "$l" | sed 's/_label$/_input/')" ;;
                            esac
                        done
                        [ -n "$temps" ] || temps="$h/temp1_input"
                        break ;;
                esac
            done
            [ -n "$temps" ] || temps=/sys/class/thermal/thermal_zone0/temp
            bl=$(ls -d /sys/class/backlight/* 2>/dev/null | head -n 1)
            read_cpu() {
                read -r _ u n s i w q sq st _ < /proc/stat
                total=$((u + n + s + i + w + q + sq + st)); idle=$((i + w))
            }
            hottest() {
                cat $temps 2>/dev/null | sort -n | tail -n 1
            }
            read_cpu; pt=$total; pi=$idle
            while :; do
                # Four temperature readings over the 2 s, and the lower
                # middle one is shown: the CCD sensors jump for a moment on
                # any burst of work, which would make the number flicker.
                ts=""
                for k in 1 2 3 4; do
                    ts="$ts $(hottest)"
                    sleep 0.5
                done
                t=$(printf '%s\n' $ts | sort -n | sed -n 2p); [ -n "$t" ] || t=0; t=$((t / 1000))
                read_cpu
                dt=$((total - pt)); di=$((idle - pi)); pt=$total; pi=$idle
                cpu=0; [ "$dt" -gt 0 ] && cpu=$((100 * (dt - di) / dt))
                mem=$(awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2 } END { printf "%d", 100 * (t - a) / t }' /proc/meminfo)
                b=-1; [ -n "$bl" ] && b=$((100 * $(cat "$bl/brightness") / $(cat "$bl/max_brightness")))
                echo "$cpu $mem $t $b"
            done`]

        stdout: SplitParser {
            onRead: line => {
                const [cpu, memory, temperature, brightness] = line.trim().split(" ").map(Number);
                bar.cpu = cpu;
                bar.memory = memory;
                bar.temperature = temperature;
                bar.brightness = brightness;
            }
        }
    }

    function changeBrightness(steps) {
        Quickshell.execDetached(["brightnessctl", "set", steps > 0 ? `+${steps}%` : `${-steps}%-`]);
        brightness = Math.max(0, Math.min(100, brightness + steps)); // until the next sample
    }

    // Keep-awake: a logind idle inhibitor, which hypridle honours. It is a
    // process rather than a Wayland inhibitor so it keeps working while the
    // bar is hidden.
    Process {
        id: keepAwake
        command: ["systemd-inhibit", "--what=idle", "--who=Quickshell bar", "--why=Keep awake (bar)", "sleep", "infinity"]
    }

    // ---- one bar per screen ---------------------------------------------------

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window

            required property var modelData
            screen: modelData

            readonly property int cols: Math.floor(width / Theme.cellW)
            readonly property var workspaces: Niri.workspacesOn(modelData.name)
            readonly property bool revealed: bar.shown || bar.hoverScreen === modelData.name

            color: "transparent"
            // Hidden: input only in the top pixel row. Shown: the whole bar,
            // backdrop included, so clicks on it don't fall through.
            mask: Region {
                item: window.revealed ? wholeBar : topEdge
            }
            anchors {
                top: true
                left: true
                right: true
            }
            // spacer, the row, spacer, then the fade
            implicitHeight: (2 * bar.spacer + 1 + bar.fade) * Theme.cellH
            exclusionMode: ExclusionMode.Ignore // it hides, so windows keep the space
            WlrLayershell.layer: WlrLayer.Top // stays on top of niri's overview
            WlrLayershell.namespace: "quickshell-bar"

            Item {
                id: topEdge
                width: parent.width
                height: 1
            }

            // The whole window: the input area while shown, and the hover
            // area that keeps a pointer-revealed bar on screen.
            Item {
                id: wholeBar
                anchors.fill: parent

                HoverHandler {
                    onHoveredChanged: {
                        if (hovered) {
                            hideTimer.stop();
                            bar.hoverScreen = window.modelData.name;
                        } else {
                            hideTimer.restart();
                        }
                    }
                }
            }

            Timer {
                id: hideTimer
                interval: bar.hoverLinger
                onTriggered: {
                    if (bar.hoverScreen === window.modelData.name)
                        bar.hoverScreen = "";
                }
            }

            // The backdrop's top, left and right fades fall off screen, so
            // only the bottom one shows. Hidden by opacity, not `visible`, so
            // the painted canvas is kept.
            DitherPanel {
                id: backdrop

                opacity: window.revealed ? 1 : 0
                x: -bar.fade * Theme.cellW
                y: -bar.fade * Theme.cellH
                width: parent.width + 2 * bar.fade * Theme.cellW
                height: parent.height + bar.fade * Theme.cellH
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, bar.backdropOpacity)
                fadeCols: bar.fade
                fadeRows: bar.fade
            }

            // The row, one spacer cell in from the top and both sides.
            Item {
                opacity: window.revealed ? 1 : 0
                enabled: window.revealed
                x: bar.spacer * Theme.cellW
                y: bar.spacer * Theme.cellH
                width: (window.cols - 2 * bar.spacer) * Theme.cellW
                height: Theme.cellH

                // Far left: keep-awake, then this screen's workspaces.
                Row {
                    id: workspaceRow

                    spacing: Theme.cellW

                    BarItem {
                        glyph: keepAwake.running ? bar.glyphs.awake : bar.glyphs.sleepy
                        textColor: Theme.muted
                        alert: keepAwake.running
                        alertColor: Theme.yellow
                        onClicked: keepAwake.running = !keepAwake.running
                    }

                    // Each workspace: its label, then an icon per window in
                    // layout order (click one to focus it). The active one is
                    // inverted, the rest bracketed, muted when empty, red
                    // when urgent.
                    //
                    //   ·1·ic·ic·   [2·ic]   [3]
                    Repeater {
                        model: window.workspaces

                        Rectangle {
                            id: workspace

                            required property var modelData
                            readonly property string label: modelData.name || String(modelData.idx)
                            readonly property int labelCols: Array.from(label).length
                            readonly property bool filled: modelData.is_active || modelData.is_urgent
                            readonly property var windows: Niri.windowsOn(modelData.id)
                            readonly property color ink: filled ? Theme.bg : windows.length === 0 ? Theme.muted : Theme.fg

                            // [ label (·icon)… ]
                            width: (2 + labelCols + 3 * windows.length) * Theme.cellW
                            height: Theme.cellH
                            color: modelData.is_urgent ? Theme.red : modelData.is_active ? Theme.accent : "transparent"

                            MouseArea {
                                anchors.fill: parent
                                onClicked: Niri.focusWorkspace(workspace.modelData)
                            }

                            Text {
                                width: parent.width
                                height: Theme.cellH
                                text: workspace.filled ? "" : "["
                                color: workspace.ink
                                font.family: Theme.cellFont
                                font.pixelSize: Theme.cellH
                                renderType: Text.NativeRendering
                            }

                            Text {
                                x: Theme.cellW
                                height: Theme.cellH
                                text: workspace.label
                                color: workspace.ink
                                font.family: Theme.cellFont
                                font.pixelSize: Theme.cellH
                                renderType: Text.NativeRendering
                            }

                            Repeater {
                                model: workspace.windows

                                // 16×16 app icon centred in a 2-cell slot,
                                // one blank cell before it.
                                Item {
                                    id: windowIcon

                                    required property var modelData
                                    required property int index

                                    x: (1 + workspace.labelCols + 1 + 3 * index) * Theme.cellW
                                    width: 2 * Theme.cellW
                                    height: Theme.cellH

                                    IconImage {
                                        id: appIcon
                                        anchors.centerIn: parent
                                        implicitSize: 16
                                        source: bar.appIcon(windowIcon.modelData.app_id)
                                        visible: status === Image.Ready
                                    }

                                    // No icon: the app ID's first letter
                                    Text {
                                        anchors.fill: parent
                                        visible: !appIcon.visible
                                        horizontalAlignment: Text.AlignHCenter
                                        text: (windowIcon.modelData.app_id || "?").charAt(0).toUpperCase()
                                        color: workspace.ink
                                        font.family: Theme.cellFont
                                        font.pixelSize: Theme.cellH
                                        renderType: Text.NativeRendering
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Niri.focusWindow(windowIcon.modelData.id)
                                    }
                                }
                            }

                            Text {
                                x: parent.width - Theme.cellW
                                height: Theme.cellH
                                text: workspace.filled ? "" : "]"
                                color: workspace.ink
                                font.family: Theme.cellFont
                                font.pixelSize: Theme.cellH
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }

                // The clock, centred on the screen's cell grid. It's the
                // bar's main element, so it's inverted.
                BarItem {
                    id: clockItem

                    x: Math.floor((parent.width - width) / 2 / Theme.cellW) * Theme.cellW
                    text: Qt.formatDateTime(clock.date, "ddd dd MMM  HH:mm")
                    inverted: true
                }

                // Title of this screen's active window, between the
                // workspaces and the clock, two cells clear of each.
                Text {
                    readonly property int startCol: Math.ceil((workspaceRow.width) / Theme.cellW) + 2

                    x: startCol * Theme.cellW
                    width: Math.max(0, Math.floor(clockItem.x / Theme.cellW) - 2 - startCol) * Theme.cellW
                    height: Theme.cellH
                    text: Niri.activeWindowOn(window.modelData.name)?.title ?? ""
                    color: Theme.fg
                    elide: Text.ElideRight
                    font.family: Theme.cellFont
                    font.pixelSize: Theme.cellH
                    renderType: Text.NativeRendering
                }

                Row {
                    id: statusRow

                    anchors.right: parent.right
                    spacing: Theme.cellW

                    // Tray: 16×16 icons, each centred in a 2-cell slot.
                    Repeater {
                        model: SystemTray.items

                        Item {
                            id: trayItem

                            required property var modelData

                            width: 2 * Theme.cellW
                            height: Theme.cellH

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 16
                                source: trayItem.modelData.icon
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    const item = trayItem.modelData;
                                    if (mouse.button === Qt.MiddleButton) {
                                        item.secondaryActivate();
                                    } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                                        if (item.hasMenu) {
                                            const pos = trayItem.mapToItem(null, 0, trayItem.height);
                                            item.display(window, pos.x, pos.y);
                                        }
                                    } else {
                                        item.activate();
                                    }
                                }
                                onWheel: event => trayItem.modelData.scroll(event.angleDelta.y / 120, false)
                            }
                        }
                    }

                    BarItem {
                        visible: bar.brightness >= 0
                        glyph: bar.glyphs.brightness
                        text: `${bar.brightness}%`
                        onScrolled: steps => bar.changeBrightness(steps)
                    }

                    BarItem {
                        id: volumeItem
                        visible: bar.sink?.audio !== undefined && bar.sink?.audio !== null
                        inverted: bar.openMixer === `${window.modelData.name}:output` // its mixer is open
                        readonly property real volume: bar.sink?.audio?.volume ?? 0
                        readonly property bool muted: bar.sink?.audio?.muted ?? false
                        glyph: muted ? bar.glyphs.volumeOff : volume > 0.66 ? bar.glyphs.volumeHigh : volume > 0.33 ? bar.glyphs.volumeMedium : bar.glyphs.volumeLow
                        // Fixed width (4 cells) whatever the level or mute state, so
                        // nothing shifts: muting only swaps the glyph and greys it.
                        text: `${Math.round(volume * 100)}%`.padStart(4)
                        textColor: muted ? Theme.muted : Theme.fg
                        onScrolled: steps => bar.changeVolume(bar.sink, steps)
                        onClicked: button => button === Qt.RightButton ? bar.toggleMute(bar.sink) : bar.toggleMixer(window.modelData.name, "output")
                    }

                    BarItem {
                        id: micItem
                        visible: bar.source?.audio !== undefined && bar.source?.audio !== null
                        inverted: bar.openMixer === `${window.modelData.name}:input` // its mixer is open
                        readonly property bool muted: bar.source?.audio?.muted ?? false
                        glyph: muted ? bar.glyphs.micOff : bar.glyphs.mic
                        text: `${Math.round((bar.source?.audio?.volume ?? 0) * 100)}%`.padStart(4) // fixed width, as above
                        textColor: muted ? Theme.muted : Theme.fg
                        onScrolled: steps => bar.changeVolume(bar.source, steps)
                        onClicked: button => button === Qt.RightButton ? bar.toggleMute(bar.source) : bar.toggleMixer(window.modelData.name, "input")
                    }

                    BarItem {
                        readonly property bool online: bar.wired !== null || bar.wifi !== null
                        glyph: bar.wired ? bar.glyphs.ethernet : bar.wifi ? bar.glyphs.wifi : bar.glyphs.offline
                        text: {
                            if (bar.wired)
                                return "";
                            if (!bar.wifi)
                                return "offline";
                            const name = bar.wifiNetwork?.name ?? "wifi";
                            return name.length > 16 ? name.slice(0, 15) + "…" : name;
                        }
                        alert: !online
                        onClicked: Quickshell.execDetached(["ghostty", "-e", "nmtui"])
                    }

                    BarItem {
                        visible: bar.btAdapter !== null
                        readonly property bool on: bar.btAdapter?.enabled ?? false
                        glyph: !on ? bar.glyphs.bluetoothOff : bar.btConnected > 0 ? bar.glyphs.bluetoothConnected : bar.glyphs.bluetooth
                        text: on && bar.btConnected > 0 ? String(bar.btConnected) : ""
                        textColor: on ? Theme.fg : Theme.muted
                        glyphColor: on && bar.btConnected > 0 ? Theme.blue : textColor
                        // Click: bluetui. Right-click: turn the adapter on/off.
                        onClicked: button => {
                            if (button === Qt.RightButton) {
                                if (bar.btAdapter)
                                    bar.btAdapter.enabled = !bar.btAdapter.enabled;
                            } else {
                                Quickshell.execDetached(["ghostty", "-e", "bluetui"]);
                            }
                        }
                    }

                    BarItem {
                        glyph: bar.glyphs.cpu
                        text: `${bar.cpu}%`
                        onClicked: Quickshell.execDetached(["ghostty", "-e", "btop"])
                    }

                    BarItem {
                        glyph: bar.glyphs.memory
                        text: `${bar.memory}%`
                        alert: bar.memory >= 90
                        onClicked: Quickshell.execDetached(["ghostty", "-e", "btop"])
                    }

                    BarItem {
                        glyph: bar.glyphs.temperature
                        text: `${bar.temperature}°`
                        alert: bar.temperature >= 80
                        onClicked: Quickshell.execDetached(["ghostty", "-e", "btop"])
                    }

                    BarItem {
                        visible: bar.hasBattery
                        glyph: bar.batteryCharging ? bar.glyphs.batteryCharging : bar.glyphs.battery
                        text: `${bar.batteryPercent}%`
                        alert: !bar.batteryCharging && bar.batteryPercent <= 30
                        alertColor: bar.batteryPercent <= 15 ? Theme.red : Theme.orange
                    }
                }
            }

            // Mixers: output under the volume item, input under the mic
            // item. Each is right-aligned to its item, on the cell grid, and
            // kept on screen. Positions come from layout coordinates (row
            // offset + status row + item), which update as the bar lays out,
            // unlike mapToItem().
            function mixerX(item, popup) {
                const right = bar.spacer * Theme.cellW + statusRow.x + item.x + item.width
                              + popup.margin * Theme.cellW;
                const x = Math.min(Math.max(0, right - popup.implicitWidth), width - popup.implicitWidth);
                return Math.floor(x / Theme.cellW) * Theme.cellW;
            }

            // While a mixer is open on this screen: a transparent window over
            // everything below the bar row, so a click outside the mixer
            // closes it. The bar row itself stays clickable (to switch
            // mixers or toggle this one off).
            PanelWindow {
                id: clickCatcher

                screen: window.screen
                visible: bar.openMixer.startsWith(window.modelData.name + ":")
                color: "transparent"
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "quickshell-mixer-catcher"

                mask: Region {
                    x: 0
                    y: 0
                    width: clickCatcher.width
                    height: clickCatcher.height

                    Region {
                        intersection: Intersection.Subtract
                        x: 0
                        y: 0
                        width: clickCatcher.width
                        height: (bar.spacer + 1) * Theme.cellH
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: bar.openMixer = ""
                }
            }

            Mixer {
                id: outputMixer
                readonly property string key: `${window.modelData.name}:output`
                screen: window.screen
                open: bar.openMixer === key
                onDismissed: if (bar.openMixer === key) bar.openMixer = ""
                posY: (bar.spacer + 1) * Theme.cellH
                posX: window.mixerX(volumeItem, outputMixer)
            }

            Mixer {
                id: inputMixer
                input: true
                readonly property string key: `${window.modelData.name}:input`
                screen: window.screen
                open: bar.openMixer === key
                onDismissed: if (bar.openMixer === key) bar.openMixer = ""
                posY: (bar.spacer + 1) * Theme.cellH
                posX: window.mixerX(micItem, inputMixer)
            }
        }
    }
}
