// Tailscale's state, from the `tailscale` CLI: `status --json` (connection,
// peers, exit nodes) and `debug prefs` (every setting `tailscale set` can
// change), polled every 5 s and right after each change.
//
// Changes go through `tailscale set`, `up` and `down`, which work without
// sudo because this user is tailscaled's operator (`tailscale set
// --operator=$USER`). Commands run one at a time, in order. The first line
// of a failed command's output is kept in `error` for the menu to show.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: ts

    // false: no tailscaled to talk to (the bar item hides).
    property bool available: false
    property var status: null
    property var prefs: null
    property string error: ""

    // BackendState: NoState, NeedsLogin, NeedsMachineAuth, Stopped, Starting, Running
    readonly property string state: status?.BackendState ?? ""
    readonly property bool running: state === "Running"
    readonly property bool needsLogin: state === "NeedsLogin" || state === "NeedsMachineAuth"
    readonly property string authUrl: status?.AuthURL ?? ""
    readonly property string ip: status?.TailscaleIPs?.[0] ?? status?.Self?.TailscaleIPs?.[0] ?? ""
    readonly property string hostName: shortName(status?.Self?.DNSName) || (status?.Self?.HostName ?? "")

    readonly property var peers: status?.Peer ? Object.values(status.Peer) : []
    // The exit node in the prefs, matched by node ID or IP; null if none.
    readonly property var exitNode: {
        const id = prefs?.ExitNodeID ?? "";
        const ip = prefs?.ExitNodeIP ?? "";
        if (!id && !ip)
            return null;
        return peers.find(p => (id && p.ID === id) || (ip && (p.TailscaleIPs ?? []).includes(ip))) ?? null;
    }
    // "auto:any" etc. when Tailscale picks the exit node itself.
    readonly property string autoExitNode: prefs?.AutoExitNode ?? ""
    readonly property string exitNodeName: exitNode ? shortName(exitNode.DNSName) || exitNode.HostName : ""
    // Peers that offer to be an exit node, and the current one, by name.
    readonly property var exitNodes: peers.filter(p => p.ExitNodeOption || p.ID === exitNode?.ID)
        .sort((a, b) => shortName(a.DNSName).localeCompare(shortName(b.DNSName)))

    // "shulker.end-ulmer.ts.net." -> "shulker"
    function shortName(dnsName) {
        return (dnsName ?? "").split(".")[0];
    }

    // ---- polling --------------------------------------------------------------

    property bool refreshPending: false

    function refresh() {
        if (poll.running)
            refreshPending = true;
        else
            poll.running = true;
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ts.refresh()
    }

    Process {
        id: poll
        // The two JSON documents, split by an ASCII record separator.
        command: ["sh", "-c", "tailscale status --json && printf '\\n\\036\\n' && tailscale debug prefs"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [status, prefs] = text.split("\x1e");
                try {
                    ts.status = JSON.parse(status);
                    ts.available = true;
                } catch (e) {
                    ts.status = null;
                    ts.available = false;
                }
                try {
                    ts.prefs = prefs ? JSON.parse(prefs) : null;
                } catch (e) {
                    ts.prefs = null;
                }
            }
        }
        onRunningChanged: {
            if (!running && ts.refreshPending) {
                ts.refreshPending = false;
                running = true;
            }
        }
    }

    // ---- changes --------------------------------------------------------------

    property var queue: []

    // args: a full command, e.g. ["tailscale", "set", "--ssh=true"]
    function run(args) {
        queue = queue.concat([args]);
        next();
    }
    function next() {
        if (runner.running || queue.length === 0)
            return;
        // Prints the exit code, then the output, so both arrive together.
        runner.command = ["sh", "-c", 'out=$("$@" 2>&1); code=$?; printf "%s\\n%s" "$code" "$out"', "sh"].concat(queue[0]);
        queue = queue.slice(1);
        runner.running = true;
    }

    // `tailscale set --<flag>=<value>`
    function set(flag, value) {
        run(["tailscale", "set", `--${flag}=${value}`]);
    }

    // The bar item's right-click and the menu's first row.
    function toggleRunning() {
        if (running) {
            run(["tailscale", "down"]);
        } else if (needsLogin && authUrl) {
            Qt.openUrlExternally(authUrl);
        } else {
            // `up` waits for a login when one is needed. The timeout ends
            // the wait: the login URL then shows in the status.
            run(["timeout", "15", "tailscale", "up"]);
        }
    }

    Process {
        id: runner
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                const code = Number(nl < 0 ? text : text.slice(0, nl));
                const out = nl < 0 ? "" : text.slice(nl + 1);
                // timeout's 124 just means `up` is waiting for a login.
                ts.error = code === 0 || code === 124 ? "" : (out.split("\n").map(l => l.trim()).find(l => l) ?? `failed (exit ${code})`);
                ts.refresh();
                ts.next();
            }
        }
    }
}
