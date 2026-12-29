pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // =========================================================================
    // PUBLIC API
    // =========================================================================

    // Current scheme mode: "dark" or "light"
    property string mode: StateService.get("theme.mode", "dark")
    readonly property bool isDarkMode: mode === "dark"

    // Matugen Material 3 scheme type:
    // scheme-fidelity keeps primary true to the wallpaper's dominant color,
    // gives tertiary a true complementary accent, and keeps surfaces refined & neutral.
    property string scheme: StateService.get("theme.scheme", "scheme-fidelity")
    readonly property var availableSchemes: [
        "scheme-fidelity",
        "scheme-expressive",
        "scheme-content",
        "scheme-tonal-spot",
        "scheme-rainbow"
    ]

    // Monotonic revision ensures QML bindings always re-evaluate on reload
    property int _revision: 0

    // Resolved color palette for the active mode
    readonly property var colors: {
        const rev = _revision;
        if (rev < 0 || !_loaded || !_palette)
            return _fallback;

        const activeScheme = _palette[mode];
        if (!activeScheme)
            return _fallback;

        return activeScheme;
    }

    // Whether matugen-generated colors are loaded
    readonly property bool loaded: _loaded

    property var _pendingCommand: null
    property bool _generating: false

    function generateFromImage(imagePath: string) {
        if (!imagePath)
            return;
        _pendingCommand = [
            "matugen", "image",
            "--mode", mode,
            "--type", scheme,
            "--source-color-index", "0",
            "--contrast", "0.25",
            "--resize-filter", "lanczos3",
            imagePath
        ];
        _generatePending();
    }

    function generateFromColor(hex: string) {
        if (!hex)
            return;
        _pendingCommand = [
            "matugen", "color", "hex",
            "--mode", mode,
            "--type", scheme,
            "--contrast", "0.25",
            hex
        ];
        _generatePending();
    }

    function setScheme(nextScheme: string) {
        if (!nextScheme)
            return;
        scheme = nextScheme;
        StateService.set("theme.scheme", nextScheme);
        const currentWall = StateService.get("wallpaper.current", "");
        if (currentWall)
            generateFromImage(currentWall);
    }

    function cycleScheme() {
        const idx = availableSchemes.indexOf(scheme);
        const next = availableSchemes[(idx + 1) % availableSchemes.length];
        setScheme(next);
    }

    function _generatePending() {
        if (_generating || !_pendingCommand)
            return;
        const command = _pendingCommand;
        _pendingCommand = null;
        _generating = true;
        _genProc.exec(command);
    }

    function _checkStartFailure() {
        if (_generating && !_genProc.running) {
            console.warn("[ThemeService] Could not start matugen");
            _generating = false;
            _generatePending();
        }
    }

    // =========================================================================
    // INTERNALS
    // =========================================================================

    readonly property string _colorsPath: Quickshell.env("HOME") + "/.cache/quickshell/colors.json"

    property var _palette: null
    property bool _loaded: false

    // Fallback colors matching the original hardcoded Config palette
    readonly property var _fallback: ({
        "primary": "#7eb8e8",
        "onPrimary": "#000000",
        "primaryContainer": "#243141",
        "onPrimaryContainer": "#d7dfeb",
        "secondary": "#a9c7df",
        "onSecondary": "#000000",
        "secondaryContainer": "#273447",
        "onSecondaryContainer": "#d7dfeb",
        "tertiary": "#f0c27b",
        "onTertiary": "#000000",
        "tertiaryContainer": "#3f3220",
        "onTertiaryContainer": "#f5e3c6",
        "surface": "#0c1118",
        "surfaceDim": "#0d141d",
        "surfaceContainer": "#273447",
        "surfaceContainerHigh": "#33465e",
        "surfaceContainerHighest": "#33465e",
        "surfaceContainerLow": "#1a2430",
        "onSurface": "#ffffff",
        "onSurfaceVariant": "#d7dfeb",
        "outline": "#9aa8bc",
        "outlineVariant": "#33465e",
        "error": "#ff5f57",
        "background": "#0c1118"
    })

    Connections {
        target: StateService
        function onStateLoaded() {
            root.mode = StateService.get("theme.mode", "dark");
            root.scheme = StateService.get("theme.scheme", "scheme-fidelity");
        }
    }

    // --- File Watcher ---
    FileView {
        id: colorFile
        path: root._colorsPath
        watchChanges: true
        printErrors: false
        onLoaded: root._parseColors()

        onFileChanged: _reloadDebounce.restart()
    }

    Timer {
        id: _reloadDebounce
        interval: 120
        onTriggered: root._loadColors()
    }

    function _loadColors() {
        colorFile.reload();
    }

    function _parseColors() {
        try {
            const raw = colorFile.text();
            if (!raw)
                return;
            const palette = JSON.parse(raw);
            const activeScheme = palette?.[mode];
            if (!activeScheme || typeof activeScheme.primary !== "string" || typeof activeScheme.surface !== "string")
                return;
            _palette = palette;
            _loaded = true;
            _revision += 1;
        } catch (error) {
            // Keep the last valid palette while Matugen is writing.
        }
    }

    // --- Generation Process ---
    Process {
        id: _genProc

        stderr: SplitParser {
            onRead: data => console.warn("[ThemeService matugen]:", data)
        }

        onRunningChanged: {
            if (!running)
                Qt.callLater(root._checkStartFailure);
        }
        onExited: (exitCode, exitStatus) => {
            root._generating = false;
            if (exitCode === 0 && exitStatus === 0) {
                // Explicitly reload colors.json instead of relying solely on inotify
                _reloadDebounce.stop();
                root._loadColors();
            } else {
                console.warn("[ThemeService] Matugen failed with exit code:", exitCode);
            }
            Qt.callLater(root._generatePending);
        }
    }
}
