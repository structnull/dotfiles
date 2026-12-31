pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool selectorVisible: false
    property string current: StateService.get("wallpaper.current", "")
    property string imageDirs: Quickshell.env("HOME") + "/Pictures/wallpapers"

    // Cached wallpaper library index (avoids re-scanning & regex-parsing 1,400+ files on every open)
    property var cachedImages: []
    property bool cacheReady: false
    property string _lastRawPaths: ""

    property string _applyingPath: ""
    property string _pendingPath: ""
    property string _palettePath: ""
    property string error: ""

    function refreshLibrary() {
        if (scanLibraryProc.running)
            return;
        scanLibraryProc.exec([
            "bash", "-c",
            "while IFS= read -r dir; do [[ -n $dir && -d $dir ]] && find -L \"$dir\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.webp' \\) -print0; done <<< \"$1\" | sort -zu",
            "wallpaper-picker", root.imageDirs
        ]);
    }

    function _applyScanOutput(rawPaths: string) {
        if (cacheReady && rawPaths === _lastRawPaths)
            return;
        _lastRawPaths = rawPaths;
        const directory = root.imageDirs.replace(/\/+$/, "") + "/";
        const list = rawPaths.split("\0");
        const parsed = [];
        for (let i = 0; i < list.length; ++i) {
            const path = list[i];
            if (!path)
                continue;
            const relativePath = path.startsWith(directory) ? path.slice(directory.length) : path;
            const label = relativePath.replace(/\.[^/.]+$/, "").replace(/\//g, " / ")
                .replace(/[-_]+/g, " ").replace(/\b\w/g, match => match.toUpperCase());
            parsed.push({
                path: path,
                url: "file://" + path.split("/").map(encodeURIComponent).join("/"),
                label: label,
                searchPath: relativePath.toLowerCase(),
                searchLabel: label.toLowerCase()
            });
        }
        cachedImages = parsed;
        cacheReady = true;
    }

    function set(path: string) {
        if (!path)
            return;
        _pendingPath = path;
        _applyPending();
    }

    function _applyPending() {
        if (_applyingPath || !_pendingPath)
            return;

        error = "";
        _applyingPath = _pendingPath;
        _pendingPath = "";
        setWallpaperProc.exec(["awww", "img", "--transition-type", "fade", "--transition-fps", "144", _applyingPath]);
    }

    function _finishApply(success: bool) {
        const path = _applyingPath;
        _applyingPath = "";
        if (success) {
            current = path;
            StateService.set("wallpaper.current", path);
            _palettePath = path;
            if (_pendingPath === path)
                _pendingPath = "";
        } else {
            error = "Could not apply " + path.split("/").pop();
            console.warn("[WallpaperService]", error);
        }
        if (!_pendingPath && _palettePath) {
            ThemeService.generateFromImage(_palettePath);
            _palettePath = "";
        }
        Qt.callLater(root._applyPending);
    }

    function _checkStartFailure() {
        if (_applyingPath && !setWallpaperProc.running)
            _finishApply(false);
    }

    function show() {
        selectorVisible = true;
        refreshLibrary();
    }

    function hide() {
        selectorVisible = false;
    }

    function toggle() {
        if (selectorVisible)
            hide();
        else
            show();
    }

    Connections {
        target: StateService

        function onStateLoaded() {
            root.current = StateService.get("wallpaper.current", "");
        }
    }

    Process {
        id: scanLibraryProc
        stdout: StdioCollector {
            onStreamFinished: root._applyScanOutput(text)
        }
    }

    Process {
        id: setWallpaperProc

        stderr: SplitParser {
            onRead: data => console.warn("[WallpaperService awww]: " + data)
        }

        onRunningChanged: {
            if (!running)
                Qt.callLater(root._checkStartFailure);
        }
        onExited: (exitCode, exitStatus) => root._finishApply(exitCode === 0 && exitStatus === 0)
    }
}
