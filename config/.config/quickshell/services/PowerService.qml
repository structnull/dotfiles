pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    property bool overlayVisible: false
    property bool overlayLoaded: false
    property string error: ""
    property bool _ipcExecuting: false
    readonly property bool executing: actionProcess.running || _ipcExecuting

    function showOverlay() {
        closeDelay.stop();
        error = "";
        overlayVisible = true;
        overlayLoaded = true;
    }

    function hideOverlay() {
        if (!overlayVisible)
            return;
        overlayVisible = false;
        closeDelay.restart();
    }

    function _isHyprlandSuccess(ok: bool, reply: string): bool {
        if (!ok)
            return false;
        const trimmed = (reply || "").trim();
        return trimmed === "" || trimmed === "ok";
    }

    function _terminateSessionFallback() {
        actionProcess.exec(["sh", "-c",
            "if [ -n \"$XDG_SESSION_ID\" ]; then exec loginctl terminate-session \"$XDG_SESSION_ID\"; fi; echo 'No graphical session ID is available.' >&2; exit 1"]);
    }

    function _logout() {
        if (HyprlandIpc.available) {
            _ipcExecuting = true;
            HyprlandIpc.request("eval hl.dispatch(hl.dsp.exit())", (ok, reply) => {
                if (root._isHyprlandSuccess(ok, reply)) {
                    root._ipcExecuting = false;
                    root.hideOverlay();
                    return;
                }
                // Fallback for non-Lua Hyprland configs where `eval` is unsupported.
                HyprlandIpc.request("dispatch exit", (ok2, reply2) => {
                    root._ipcExecuting = false;
                    if (root._isHyprlandSuccess(ok2, reply2)) {
                        root.hideOverlay();
                    } else {
                        root._terminateSessionFallback();
                    }
                });
            });
        } else {
            _terminateSessionFallback();
        }
    }

    function executeAction(actionId: string) {
        if (executing)
            return;
        error = "";
        switch (actionId) {
        case "shutdown":
            actionProcess.exec(["systemctl", "poweroff"]);
            break;
        case "reboot":
        case "suspend":
        case "hibernate":
            actionProcess.exec(["systemctl", actionId]);
            break;
        case "lock":
            Quickshell.execDetached(["sh", "-c",
                "if [ -n \"$HYPRLAND_INSTANCE_SIGNATURE\" ] && command -v hyprlock >/dev/null; then exec hyprlock; fi; if command -v swaylock >/dev/null; then exec swaylock; fi; exec loginctl lock-session"]);
            hideOverlay();
            break;
        case "logout":
            _logout();
            break;
        }
    }

    Timer {
        id: closeDelay
        interval: 350
        onTriggered: root.overlayLoaded = false
    }

    Process {
        id: actionProcess
        stderr: StdioCollector { id: errorOutput }
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                root.hideOverlay();
            } else {
                root.error = errorOutput.text.trim() || "The power action failed.";
                console.warn("[PowerService]", root.error);
            }
        }
    }
}
