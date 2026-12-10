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
        if (!statusProbe.running)
            statusProbe.running = true;
    }

    // =========================================================================
    // INTERNALS
    // =========================================================================

    function applyShader(active: bool) {
        root.shaderActive = active;
        root.stateLoaded = true;

        if (applyProcess.running) {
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
        // shader pass and preserves direct scanout. Hyprland 0.56+ parses via
        // the Lua config, so set through hyprctl eval.
        const shaderPath = JSON.stringify(active ? (root.shaderDir + "/grayscale.glsl") : "");
        applyProcess.exec(["hyprctl", "eval", "hl.config({decoration = {screen_shader = " + shaderPath + "}})"]);
    }

    // =========================================================================
    // PROCESSES
    // =========================================================================

    // Probe the current shader state from Hyprland on startup
    Process {
        id: statusProbe
        command: ["hyprctl", "getoption", "decoration:screen_shader"]

        stdout: StdioCollector { id: shaderStatus }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.shaderActive = false;
                root.stateLoaded = true;
                return;
            }

            const text = shaderStatus.text;

            // Check if the output contains the grayscale shader path
            const match = text.match(/^str:\s*(.+)$/m);
            const path = match ? match[1].trim() : "";
            const marker = "shaders/grayscale.glsl";
            root.shaderActive = path.length >= marker.length
                && path.indexOf(marker, path.length - marker.length) !== -1;
            root.stateLoaded = true;
        }
    }

    // Apply shader change
    Process {
        id: applyProcess
        onExited: (exitCode, exitStatus) => {
            if (root.hasPendingApply) {
                root.hasPendingApply = false;
                root.runApply(root.pendingActive);
                return;
            }
            if (exitCode !== 0 || exitStatus !== 0)
                root.refresh();
        }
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
