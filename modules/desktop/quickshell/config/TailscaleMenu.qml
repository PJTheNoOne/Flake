// Tailscale menu: a popup (BarPopup.qml) under the bar's Tailscale item.
//
//   Tailscale ─────────────────────────────────
//    [■] Connected                100.118.185.44   ← click: up / down
//    [■] Use Tailscale DNS
//    [■] Accept routes
//   Exit node ─────────────────────────────────
//    None
//    Auto                           best online
//    shulker (inverted: in use)
//    bookshelf                          offline
//    [ ] Allow LAN access
//   ► More settings ───────────────────────────   ← click to expand
//    [ ] SSH server   … every other `tailscale set` setting
//    Hostname          [commandblock        ]   ← Enter applies, Esc reverts
//
// Settings show `tailscale debug prefs`, so they're right even while
// disconnected, and can be changed then too. Taller than the screen, the
// contents scroll a whole cell row at a time.
import QtQuick

BarPopup {
    id: menu

    cols: 46
    layerName: "quickshell-tailscale"

    readonly property int fieldCols: 20 // text box width, inside its [ ]

    // "More settings" open. Kept between openings.
    property bool expanded: false

    readonly property var prefs: Tailscale.prefs ?? ({})
    readonly property var advertised: prefs.AdvertiseRoutes ?? []
    readonly property bool advertisesExitNode: advertised.includes("0.0.0.0/0") || advertised.includes("::/0")
    readonly property var subnetRoutes: advertised.filter(r => r !== "0.0.0.0/0" && r !== "::/0")

    // Advertised subnet routes and exit node are one pref, so both flags
    // go together and neither change undoes the other.
    function advertise(routes, exitNode) {
        Tailscale.run(["tailscale", "set", `--advertise-routes=${routes}`, `--advertise-exit-node=${exitNode}`]);
    }

    onVisibleChanged: {
        if (visible)
            Tailscale.refresh();
    }

    // ---- pieces ----

    // One cell row of text in the VGA font.
    component Cell: Text {
        height: Theme.cellH
        color: Theme.fg
        elide: Text.ElideRight
        font.family: Theme.cellFont
        font.pixelSize: Theme.cellH
        renderType: Text.NativeRendering
    }

    // Section header: "Title ─────…" across the content width.
    component Header: CellText {
        property string title
        text: title + " " + "─".repeat(Math.max(0, menu.cols - Array.from(title).length - 1))
        color: Theme.muted
    }

    // A list row: an optional [■] check, a label, and a note right-justified
    // at the far end. `selected` inverts it (a picked choice).
    component Option: Rectangle {
        id: option

        property string label
        property string note: ""
        property int check: -1 // -1: no box, 0: [ ], 1: [■]
        property bool selected: false
        property bool dim: false
        signal activated

        readonly property color ink: selected ? Theme.bg : dim ? Theme.muted : Theme.fg
        readonly property int noteCols: Array.from(note).length

        x: Theme.cellW
        width: (menu.cols - 2) * Theme.cellW
        height: Theme.cellH
        color: selected ? Theme.accent : "transparent"

        Cell {
            x: Theme.cellW
            // the note, then a gap of 2 cells, come off the far end
            width: option.width - (option.noteCols ? option.noteCols + 4 : 2) * Theme.cellW
            text: (option.check < 0 ? "" : option.check ? "[■] " : "[ ] ") + option.label
            color: option.ink
        }
        Cell {
            x: option.width - (option.noteCols + 1) * Theme.cellW
            width: option.noteCols * Theme.cellW
            visible: option.noteCols > 0
            text: option.note
            color: option.selected ? Theme.bg : Theme.muted
        }
        MouseArea {
            anchors.fill: parent
            onClicked: option.activated()
        }
    }

    // A labelled text box: [value              ]. Enter applies, Escape or
    // clicking away puts back the current value.
    component Field: Item {
        id: field

        property string label
        property string value
        property string placeholder: ""
        signal submitted(string text)

        onValueChanged: {
            if (!input.activeFocus)
                input.text = value;
        }

        x: Theme.cellW
        width: (menu.cols - 2) * Theme.cellW
        height: Theme.cellH

        Cell {
            x: Theme.cellW
            width: box.x - 3 * Theme.cellW
            text: field.label
        }

        Item {
            id: box
            x: field.width - (menu.fieldCols + 3) * Theme.cellW
            width: (menu.fieldCols + 2) * Theme.cellW
            height: Theme.cellH

            Cell {
                width: Theme.cellW
                text: "["
                color: input.activeFocus ? Theme.accent : Theme.muted
            }
            TextInput {
                id: input
                x: Theme.cellW
                width: menu.fieldCols * Theme.cellW
                height: Theme.cellH
                clip: true
                color: Theme.fg
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                selectByMouse: true
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.cellFont
                font.pixelSize: Theme.cellH
                renderType: Text.NativeRendering
                // The VGA cursor: a whole cell wide, in its bottom 2 pixel rows.
                cursorDelegate: Rectangle {
                    width: Theme.cellW
                    height: 2
                    y: Theme.cellH - 2
                    color: Theme.accent
                    visible: input.cursorVisible
                }

                Component.onCompleted: text = field.value
                onActiveFocusChanged: {
                    if (!activeFocus)
                        text = field.value;
                }
                onAccepted: {
                    if (text !== field.value)
                        field.submitted(text.trim());
                    menu.releaseFocus();
                }
                Keys.onEscapePressed: menu.releaseFocus()

                Cell {
                    width: parent.width
                    visible: !input.text && !input.activeFocus
                    text: field.placeholder
                    color: Theme.muted
                }
            }
            Cell {
                x: (menu.fieldCols + 1) * Theme.cellW
                width: Theme.cellW
                text: "]"
                color: input.activeFocus ? Theme.accent : Theme.muted
            }
        }
    }

    // ---- contents ----

    Flickable {
        id: scroller

        width: menu.cols * Theme.cellW
        height: Math.min(content.height, menu.maxRows * Theme.cellH)
        contentHeight: content.height
        clip: true
        interactive: false // the wheel scrolls whole rows (below), never part of one

        WheelHandler {
            onWheel: event => {
                const rows = event.angleDelta.y > 0 ? -2 : 2;
                const max = Math.max(0, scroller.contentHeight - scroller.height);
                scroller.contentY = Math.max(0, Math.min(max, scroller.contentY + rows * Theme.cellH));
            }
        }

        Column {
            id: content

            width: menu.cols * Theme.cellW
            spacing: Theme.cellH // one blank row between items

            Header {
                title: "Tailscale"
            }
            Option {
                check: Tailscale.running ? 1 : 0
                label: Tailscale.needsLogin ? (Tailscale.authUrl ? "Log in" : "Needs login")
                     : Tailscale.state === "Starting" ? "Connecting…"
                     : Tailscale.running ? "Connected" : "Disconnected"
                note: Tailscale.needsLogin && Tailscale.authUrl ? "opens browser" : Tailscale.ip
                onActivated: Tailscale.toggleRunning()
            }
            Cell {
                x: 2 * Theme.cellW
                width: (menu.cols - 4) * Theme.cellW
                visible: Tailscale.error !== ""
                text: Tailscale.error
                color: Theme.red
            }
            Option {
                check: menu.prefs.CorpDNS ? 1 : 0
                label: "Use Tailscale DNS"
                note: "MagicDNS"
                onActivated: Tailscale.set("accept-dns", !menu.prefs.CorpDNS)
            }
            Option {
                check: menu.prefs.RouteAll ? 1 : 0
                label: "Accept routes"
                note: "subnets"
                onActivated: Tailscale.set("accept-routes", !menu.prefs.RouteAll)
            }

            Header {
                title: "Exit node"
            }
            Option {
                label: "None"
                selected: !Tailscale.exitNode && !Tailscale.autoExitNode
                onActivated: Tailscale.set("exit-node", "")
            }
            Option {
                label: "Auto"
                note: "best online"
                selected: Tailscale.autoExitNode !== ""
                onActivated: Tailscale.set("exit-node", "auto:any")
            }
            Repeater {
                model: Tailscale.exitNodes

                Option {
                    required property var modelData
                    label: Tailscale.shortName(modelData.DNSName) || modelData.HostName
                    note: modelData.Online ? (modelData.Location?.City ?? "") : "offline"
                    dim: !modelData.Online
                    selected: modelData.ID === Tailscale.exitNode?.ID && !Tailscale.autoExitNode
                    onActivated: Tailscale.set("exit-node", modelData.TailscaleIPs?.[0] ?? Tailscale.shortName(modelData.DNSName))
                }
            }
            Option {
                check: menu.prefs.ExitNodeAllowLANAccess ? 1 : 0
                label: "Allow LAN access"
                note: "with exit node"
                onActivated: Tailscale.set("exit-node-allow-lan-access", !menu.prefs.ExitNodeAllowLANAccess)
            }

            // "► More settings ───" across the content width; click to open.
            Item {
                width: content.width
                height: Theme.cellH

                Header {
                    title: (menu.expanded ? "▼ " : "► ") + "More settings"
                    color: Theme.fg
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: menu.expanded = !menu.expanded
                }
            }

            // Everything else `tailscale set` changes. A Column with the
            // same spacing, so it can be hidden in one go.
            Column {
                visible: menu.expanded
                width: content.width
                spacing: Theme.cellH

                Option {
                    check: menu.prefs.RunSSH ? 1 : 0
                    label: "SSH server"
                    note: "per tailnet ACLs"
                    onActivated: Tailscale.set("ssh", !menu.prefs.RunSSH)
                }
                Option {
                    check: menu.prefs.ShieldsUp ? 1 : 0
                    label: "Shields up"
                    note: "block incoming"
                    onActivated: Tailscale.set("shields-up", !menu.prefs.ShieldsUp)
                }
                Option {
                    check: menu.advertisesExitNode ? 1 : 0
                    label: "Advertise exit node"
                    onActivated: menu.advertise(menu.subnetRoutes.join(","), !menu.advertisesExitNode)
                }
                Field {
                    label: "Advertise routes"
                    value: menu.subnetRoutes.join(",")
                    placeholder: "10.0.0.0/8,…"
                    onSubmitted: text => menu.advertise(text, menu.advertisesExitNode)
                }
                Option {
                    check: menu.prefs.NoSNAT ? 0 : 1
                    label: "SNAT subnet routes"
                    onActivated: Tailscale.set("snat-subnet-routes", !!menu.prefs.NoSNAT)
                }
                Option {
                    check: menu.prefs.NoStatefulFiltering ? 0 : 1
                    label: "Stateful filtering"
                    note: "forwarded"
                    onActivated: Tailscale.set("stateful-filtering", !!menu.prefs.NoStatefulFiltering)
                }
                Option {
                    check: menu.prefs.AppConnector?.Advertise ? 1 : 0
                    label: "App connector"
                    onActivated: Tailscale.set("advertise-connector", !menu.prefs.AppConnector?.Advertise)
                }
                Option {
                    check: menu.prefs.RunWebClient ? 1 : 0
                    label: "Web client"
                    note: "port 5252"
                    onActivated: Tailscale.set("webclient", !menu.prefs.RunWebClient)
                }
                Option {
                    check: menu.prefs.AutoUpdate?.Apply ? 1 : 0
                    label: "Auto-update"
                    onActivated: Tailscale.set("auto-update", !menu.prefs.AutoUpdate?.Apply)
                }
                Option {
                    check: menu.prefs.AutoUpdate?.Check ? 1 : 0
                    label: "Update check"
                    onActivated: Tailscale.set("update-check", !menu.prefs.AutoUpdate?.Check)
                }
                Option {
                    check: menu.prefs.PostureChecking ? 1 : 0
                    label: "Report posture"
                    onActivated: Tailscale.set("report-posture", !menu.prefs.PostureChecking)
                }

                // Netfilter mode: on / nodivert / off, the current one inverted.
                // NetfilterMode in the prefs: 0 off, 1 nodivert, 2 on.
                Item {
                    x: Theme.cellW
                    width: (menu.cols - 2) * Theme.cellW
                    height: Theme.cellH

                    Cell {
                        x: Theme.cellW
                        text: "Netfilter mode"
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.cellW

                        Repeater {
                            model: [["on", 2], ["nodivert", 1], ["off", 0]]

                            BarItem {
                                required property var modelData
                                text: modelData[0]
                                inverted: menu.prefs.NetfilterMode === modelData[1]
                                textColor: Theme.muted
                                onClicked: Tailscale.set("netfilter-mode", modelData[0])
                            }
                        }
                    }
                }

                Field {
                    label: "Hostname"
                    value: menu.prefs.Hostname ?? ""
                    placeholder: Tailscale.status?.Self?.HostName ?? "from the OS"
                    onSubmitted: text => Tailscale.set("hostname", text)
                }
                Field {
                    label: "Operator"
                    value: menu.prefs.OperatorUser ?? ""
                    placeholder: "root only"
                    onSubmitted: text => Tailscale.set("operator", text)
                }
                Field {
                    label: "Nickname"
                    value: menu.prefs.ProfileName ?? ""
                    placeholder: "account name"
                    onSubmitted: text => Tailscale.set("nickname", text)
                }
                Field {
                    label: "Relay server port"
                    value: menu.prefs.RelayServerPort === undefined || menu.prefs.RelayServerPort === null ? "" : String(menu.prefs.RelayServerPort)
                    placeholder: "off"
                    onSubmitted: text => Tailscale.set("relay-server-port", text)
                }
                Field {
                    label: "Relay endpoints"
                    value: (menu.prefs.RelayServerStaticEndpoints ?? []).join(",")
                    placeholder: "ip:port,…"
                    onSubmitted: text => Tailscale.set("relay-server-static-endpoints", text)
                }
            }
        }
    }
}
