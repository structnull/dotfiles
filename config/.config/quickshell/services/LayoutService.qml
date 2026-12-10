pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property var supportedLayouts: ["dwindle", "master", "scrolling", "monocle"]
    property string currentLayout: "dwindle"
    property string previousLayout: "monocle"
    property bool visible: false

    readonly property int activeWorkspaceId: Hyprland.focusedMonitor?.activeWorkspace?.id ?? -1

    onActiveWorkspaceIdChanged: syncDelay.restart()

    function show(layout: string) {
        const normalized = (layout || "").toLowerCase().trim();
        if (!supportedLayouts.includes(normalized))
            return;

        if (currentLayout !== "" && currentLayout !== normalized)
            previousLayout = currentLayout;

        currentLayout = normalized;
        visible = true;
        hideTimer.restart();
    }

    function setLayout(layout: string) {
        const normalized = (layout || "").toLowerCase().trim();
        if (!supportedLayouts.includes(normalized))
            return;

        const luaCode =
            "local ws = hl.get_active_special_workspace() or hl.get_active_workspace(); " +
            "if ws then hl.workspace_rule({ workspace = ws.special and tostring(ws.name) or tostring(ws.id), layout = \"" +
            normalized + "\" }) end";

        Quickshell.execDetached(["hyprctl", "eval", luaCode]);
        show(normalized);
    }

    function cycleLayout(step: int) {
        const idx = supportedLayouts.indexOf(currentLayout);
        const start = idx >= 0 ? idx : 0;
        const delta = step >= 0 ? 1 : -1;
        const next = supportedLayouts[(start + delta + supportedLayouts.length) % supportedLayouts.length];
        setLayout(next);
    }

    function togglePrevious() {
        if (previousLayout && previousLayout !== currentLayout && supportedLayouts.includes(previousLayout)) {
            setLayout(previousLayout);
        } else {
            cycleLayout(1);
        }
    }

    function syncActiveLayout() {
        if (syncLayoutProc.running)
            return;
        syncLayoutProc.running = true;
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activespecial" || event.name === "workspacev2" || event.name === "focusedmonv2")
                syncDelay.restart();
        }
    }

    Timer {
        id: syncDelay
        interval: 40
        onTriggered: root.syncActiveLayout()
    }

    Timer {
        id: hideTimer
        interval: 1400
        onTriggered: root.visible = false
    }

    // Silently sync active/special workspace tiled_layout on startup and workspace change
    Process {
        id: syncLayoutProc
        running: true
        command: [
            "hyprctl",
            "repl",
            "local ws = hl.get_active_special_workspace() or hl.get_active_workspace(); return ws and ws.tiled_layout or \"dwindle\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const layout = text.trim().toLowerCase();
                if (root.supportedLayouts.includes(layout)) {
                    if (root.currentLayout !== "" && root.currentLayout !== layout)
                        root.previousLayout = root.currentLayout;
                    root.currentLayout = layout;
                }
            }
        }
    }
}
