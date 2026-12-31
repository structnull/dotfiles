pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Singleton {
    id: root

    readonly property var supportedLayouts: ["dwindle", "master", "scrolling", "monocle"]
    property string currentLayout: "dwindle"
    property string previousLayout: "monocle"
    property bool visible: false
    property bool specialActive: false

    readonly property var focusedWorkspace: Hyprland.focusedMonitor?.activeWorkspace ?? Hyprland.focusedWorkspace ?? null
    readonly property int activeWorkspaceId: focusedWorkspace?.id ?? -1
    readonly property string nativeTiledLayout: {
        const ipc = focusedWorkspace?.lastIpcObject;
        if (!ipc)
            return "";
        return String(ipc.tiledLayout || ipc.tiled_layout || "").trim().toLowerCase();
    }

    function _applyObservedLayout(layout: string) {
        const normalized = (layout || "").trim().toLowerCase();
        if (!supportedLayouts.includes(normalized))
            return;
        if (currentLayout !== "" && currentLayout !== normalized)
            previousLayout = currentLayout;
        currentLayout = normalized;
    }

    onNativeTiledLayoutChanged: {
        if (!specialActive && nativeTiledLayout !== "")
            _applyObservedLayout(nativeTiledLayout);
    }

    onActiveWorkspaceIdChanged: {
        if (!specialActive && nativeTiledLayout !== "")
            _applyObservedLayout(nativeTiledLayout);
        else
            syncDelay.restart();
    }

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

        HyprlandIpc.request("eval " + luaCode, (ok) => {
            if (ok)
                Hyprland.refreshWorkspaces();
        });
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
        if (!specialActive && nativeTiledLayout !== "") {
            _applyObservedLayout(nativeTiledLayout);
            return;
        }
        // Only query the Hyprland UNIX socket directly for special workspaces or startup fallback.
        HyprlandIpc.request(
            "repl local ws = hl.get_active_special_workspace() or hl.get_active_workspace(); return ws and ws.tiled_layout or \"dwindle\"",
            (ok, reply) => {
                if (ok)
                    root._applyObservedLayout(reply);
            }
        );
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activespecial") {
                const parts = (event.data ?? "").split(",");
                root.specialActive = (parts[0] ?? "") !== "";
                syncDelay.restart();
            } else if (event.name === "workspacev2" || event.name === "focusedmonv2") {
                if (root.specialActive || root.nativeTiledLayout === "")
                    syncDelay.restart();
            }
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

    Component.onCompleted: {
        if (nativeTiledLayout !== "")
            _applyObservedLayout(nativeTiledLayout);
        else
            syncActiveLayout();
    }
}
