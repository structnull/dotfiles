pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    // =========================================================================
    // STATE
    // =========================================================================

    readonly property string shaderDir: Quickshell.shellPath("shaders")

    property bool stateLoaded: false
    property bool shaderActive: false
    readonly property bool enabled: stateLoaded && shaderActive

    property bool _probing: false
    property bool _applying: false
    property bool hasPendingApply: false
    property bool pendingActive: false

    // =========================================================================
    // PUBLIC API
    // =========================================================================

    function toggle() {
        setGrayscale(!enabled);
    }

    function setGrayscale(value: bool) {
        applyShader(value);
    }

    function refresh() {
        if (_probing)
            return;
        _probing = true;
        HyprlandIpc.request("getoption decoration:screen_shader", (ok, text) => {
            root._probing = false;
            if (!ok) {
                root.shaderActive = false;
                root.stateLoaded = true;
                return;
            }
            const match = text.match(/^str:\s*(.+)$/m);
            const path = match ? match[1].trim() : "";
            const marker = "shaders/grayscale.glsl";
            root.shaderActive = path.length >= marker.length
                && path.indexOf(marker, path.length - marker.length) !== -1;
            root.stateLoaded = true;
        });
    }

    // =========================================================================
    // INTERNALS
    // =========================================================================

    function applyShader(active: bool) {
        root.shaderActive = active;
        root.stateLoaded = true;

        if (_applying) {
            root.pendingActive = active;
            root.hasPendingApply = true;
            return;
        }

        runApply(active);
    }

    function runApply(active: bool) {
        if (active && root.shaderDir === "")
            return;

        // Clear screen_shader to "" on disable so Hyprland skips the fullscreen
        // shader pass and preserves direct scanout.
        _applying = true;
        const shaderPath = JSON.stringify(active ? (root.shaderDir + "/grayscale.glsl") : "");
        HyprlandIpc.request("eval hl.config({decoration = {screen_shader = " + shaderPath + "}})", (ok) => {
            root._applying = false;
            if (root.hasPendingApply) {
                root.hasPendingApply = false;
                root.runApply(root.pendingActive);
                return;
            }
            if (!ok)
                root.refresh();
        });
    }

    Component.onCompleted: refresh()

    // =========================================================================
    // IPC — controllable via: qs ipc call grayscale <function>
    // =========================================================================

    IpcHandler {
        target: "grayscale"

        function status(): string {
            return JSON.stringify({ enabled: root.enabled });
        }

        function refresh(): void {
            root.refresh();
        }

        function enable(): string {
            root.setGrayscale(true);
            return "enabled";
        }

        function disable(): string {
            root.setGrayscale(false);
            return "disabled";
        }

        function toggle(): string {
            const enabling = !root.enabled;
            root.setGrayscale(enabling);
            return enabling ? "enabled" : "disabled";
        }
    }
}
