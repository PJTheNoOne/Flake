// niri's state, kept live from `niri msg --json event-stream`: workspaces,
// windows, the focused window and whether the overview is open.
//
// The stream starts with the full state (WorkspacesChanged, WindowsChanged,
// OverviewOpenedOrClosed, ...) and then sends each change, so nothing here
// polls. If niri goes away the stream ends; it is restarted a second later.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool overviewOpen: false
    // niri's workspace objects ({ id, idx, name, output, is_active,
    // is_focused, is_urgent, ... }), sorted by output then idx.
    property var workspaces: []
    // niri's window objects ({ id, title, app_id, workspace_id, is_focused,
    // is_urgent, ... }), keyed by id.
    property var windows: ({})
    property var focusedWindowId: null
    readonly property var focusedWindow: focusedWindowId === null ? null : (windows[focusedWindowId] ?? null)

    // Window count per workspace id.
    readonly property var windowCounts: {
        const counts = {};
        for (const id in windows) {
            const ws = windows[id].workspace_id;
            counts[ws] = (counts[ws] ?? 0) + 1;
        }
        return counts;
    }

    function workspacesOn(output) {
        return workspaces.filter(ws => ws.output === output);
    }

    // Windows on workspace `id`, in layout order: columns left to right,
    // top to bottom within a column, floating windows last.
    function windowsOn(id) {
        const position = w => w.layout?.pos_in_scrolling_layout ?? [1e6, w.id];
        return Object.values(windows)
            .filter(w => w.workspace_id === id)
            .sort((a, b) => {
                const pa = position(a), pb = position(b);
                return pa[0] - pb[0] || pa[1] - pb[1];
            });
    }

    function focusWindow(id) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)]);
    }

    // The active window of the workspace shown on `output`. niri drops
    // keyboard focus while the overview is open, but each workspace keeps
    // its active window, so this still names the window you were in.
    function activeWindowOn(output) {
        const ws = workspaces.find(w => w.output === output && w.is_active);
        return ws && ws.active_window_id !== null ? (windows[ws.active_window_id] ?? null) : null;
    }

    // niri's CLI takes a workspace index on the focused monitor, so a
    // workspace on another monitor needs that monitor focused first. Only
    // then: focus-monitor warps the pointer to the monitor's centre, even
    // when it's already focused.
    function focusWorkspace(ws) {
        const focusedOutput = workspaces.find(w => w.is_focused)?.output;
        if (ws.output === focusedOutput)
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(ws.idx)]);
        else
            Quickshell.execDetached(["sh", "-c", 'niri msg action focus-monitor "$1" && niri msg action focus-workspace "$2"',
                                     "sh", ws.output, String(ws.idx)]);
    }

    function setWorkspaces(list) {
        workspaces = list.slice().sort((a, b) => a.output === b.output ? a.idx - b.idx : a.output.localeCompare(b.output));
    }

    // Copy, change one window, reassign, so bindings see the change.
    function updateWindow(id, change) {
        const next = Object.assign({}, windows);
        change(next, id);
        windows = next;
    }

    function handle(event) {
        const [kind, data] = Object.entries(event)[0] ?? [];
        switch (kind) {
        case "OverviewOpenedOrClosed":
            overviewOpen = data.is_open;
            break;
        case "WorkspacesChanged":
            setWorkspaces(data.workspaces);
            break;
        case "WorkspaceActivated": {
            const target = workspaces.find(ws => ws.id === data.id);
            if (!target)
                break;
            setWorkspaces(workspaces.map(ws => Object.assign({}, ws, {
                is_active: ws.output === target.output ? ws.id === data.id : ws.is_active,
                is_focused: data.focused ? ws.id === data.id : ws.is_focused
            })));
            break;
        }
        case "WorkspaceActiveWindowChanged":
            setWorkspaces(workspaces.map(ws => ws.id === data.workspace_id ? Object.assign({}, ws, { active_window_id: data.active_window_id }) : ws));
            break;
        case "WorkspaceUrgencyChanged":
            setWorkspaces(workspaces.map(ws => ws.id === data.id ? Object.assign({}, ws, { is_urgent: data.urgent }) : ws));
            break;
        case "WindowsChanged": {
            const next = {};
            focusedWindowId = null;
            for (const w of data.windows) {
                next[w.id] = w;
                if (w.is_focused)
                    focusedWindowId = w.id;
            }
            windows = next;
            break;
        }
        case "WindowOpenedOrChanged":
            updateWindow(data.window.id, next => next[data.window.id] = data.window);
            if (data.window.is_focused)
                focusedWindowId = data.window.id;
            break;
        case "WindowClosed":
            updateWindow(data.id, next => delete next[data.id]);
            if (focusedWindowId === data.id)
                focusedWindowId = null;
            break;
        case "WindowFocusChanged":
            focusedWindowId = data.id;
            break;
        case "WindowLayoutsChanged": {
            // [[id, layout], ...]: windows moved or resized
            const next = Object.assign({}, windows);
            for (const [id, layout] of data.changes) {
                if (next[id])
                    next[id] = Object.assign({}, next[id], { layout });
            }
            windows = next;
            break;
        }
        case "WindowUrgencyChanged":
            if (windows[data.id])
                updateWindow(data.id, next => next[data.id] = Object.assign({}, next[data.id], { is_urgent: data.urgent }));
            break;
        }
    }

    Process {
        id: stream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true

        stdout: SplitParser {
            onRead: line => {
                try {
                    root.handle(JSON.parse(line));
                } catch (e) {
                    console.warn("Niri: cannot handle event:", e, line);
                }
            }
        }
        onExited: restart.start()
    }

    Timer {
        id: restart
        interval: 1000
        onTriggered: stream.running = true
    }
}
