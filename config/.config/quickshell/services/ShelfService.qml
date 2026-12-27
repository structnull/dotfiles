pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // =========================================================================
    // PUBLIC STATE
    // =========================================================================

    property bool overlayVisible: false
    property bool overlayLoaded: false
    property bool dragHovering: false
    property bool barDragHovering: false
    property bool cardDragHovering: false
    property bool openedByDrag: false
    property bool draggingOut: false

    property var items: []
    property string statusToast: ""

    readonly property int count: items.length
    readonly property bool isDropActive: barDragHovering || cardDragHovering || dragHovering

    // =========================================================================
    // VISIBILITY & DRAG-REVEAL API
    // =========================================================================

    function show() {
        closeDelay.stop();
        dragLeaveTimer.stop();
        hoverBridgeTimer.stop();
        openedByDrag = false;
        overlayLoaded = true;
        overlayVisible = true;
    }

    function hide() {
        dragLeaveTimer.stop();
        hoverBridgeTimer.stop();
        barDragHovering = false;
        cardDragHovering = false;
        dragHovering = false;
        openedByDrag = false;
        if (!overlayVisible)
            return;
        overlayVisible = false;
        closeDelay.restart();
    }

    function toggle() {
        if (overlayVisible)
            hide();
        else
            show();
    }

    function setBarDragHover(active: bool) {
        if (draggingOut)
            return;
        barDragHovering = active;
        _updateDragState(active);
    }

    function setCardDragHover(active: bool) {
        if (draggingOut)
            return;
        cardDragHovering = active;
        _updateDragState(active);
    }

    function _updateDragState(entering: bool) {
        if (entering) {
            hoverBridgeTimer.stop();
            closeDelay.stop();
            dragLeaveTimer.stop();
            dragHovering = true;
            if (!overlayVisible) {
                openedByDrag = true;
                overlayLoaded = true;
                overlayVisible = true;
            }
        } else if (!barDragHovering && !cardDragHovering) {
            hoverBridgeTimer.restart();
            dragLeaveTimer.restart();
        }
    }

    // =========================================================================
    // ITEM MANAGEMENT
    // =========================================================================

    function _encodeFileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function _decodeFileUrl(raw): string {
        if (!raw)
            return "";
        let str = String(raw).trim();
        if (!str)
            return "";
        if (str.startsWith("file://localhost/"))
            str = str.slice("file://localhost".length);
        else if (str.startsWith("file://"))
            str = str.slice("file://".length);
        else if (!str.startsWith("/"))
            return "";
        try {
            str = decodeURIComponent(str);
        } catch (e) {
            // Keep raw string if malformed percent encoding
        }
        if (str.length > 1 && str.endsWith("/"))
            str = str.slice(0, -1);
        return str;
    }

    function _isImageExt(extLower: string): bool {
        switch (extLower) {
        case "png":
        case "jpg":
        case "jpeg":
        case "webp":
        case "gif":
        case "bmp":
        case "svg":
        case "avif":
        case "ico":
            return true;
        default:
            return false;
        }
    }

    function _iconForFile(extLower: string, isDir: bool): string {
        if (isDir)
            return "󰉋";
        if (_isImageExt(extLower))
            return "󰋩";
        switch (extLower) {
        case "pdf":
            return "󰈦";
        case "mp4":
        case "mkv":
        case "mov":
        case "webm":
        case "avi":
            return "󰕧";
        case "mp3":
        case "wav":
        case "flac":
        case "ogg":
        case "m4a":
            return "󰎆";
        case "zip":
        case "tar":
        case "gz":
        case "xz":
        case "zst":
        case "7z":
        case "rar":
            return "󰀼";
        case "js":
        case "ts":
        case "tsx":
        case "jsx":
        case "py":
        case "rs":
        case "go":
        case "c":
        case "cpp":
        case "h":
        case "qml":
        case "lua":
        case "sh":
        case "json":
        case "toml":
        case "yaml":
        case "yml":
        case "nix":
            return "󰈮";
        case "md":
        case "txt":
        case "log":
        case "csv":
            return "󰈙";
        default:
            return "󰈔";
        }
    }

    function _buildEntry(path: string, isDir: bool): var {
        const parts = path.split("/");
        const name = parts[parts.length - 1] || path;
        const dotIdx = (!isDir && name.lastIndexOf(".") > 0) ? name.lastIndexOf(".") : -1;
        const extLower = dotIdx > 0 ? name.slice(dotIdx + 1).toLowerCase() : "";
        return {
            path: path,
            url: _encodeFileUrl(path),
            name: name,
            ext: isDir ? "DIR" : (extLower ? extLower.toUpperCase().slice(0, 5) : "FILE"),
            isImage: !isDir && _isImageExt(extLower),
            isDir: isDir,
            icon: _iconForFile(extLower, isDir)
        };
    }

    function addPaths(rawPaths: var) {
        if (!rawPaths || rawPaths.length === 0)
            return;

        const next = items.slice();
        let addedCount = 0;
        const newlyAdded = [];

        for (let i = 0; i < rawPaths.length; i++) {
            const p = _decodeFileUrl(rawPaths[i]);
            if (!p)
                continue;
            let exists = false;
            for (let j = 0; j < next.length; j++) {
                if (next[j].path === p) {
                    exists = true;
                    break;
                }
            }
            if (!exists) {
                next.push(_buildEntry(p, false));
                newlyAdded.push(p);
                addedCount++;
            }
        }

        hoverBridgeTimer.stop();
        dragLeaveTimer.stop();
        barDragHovering = false;
        cardDragHovering = false;
        dragHovering = false;
        openedByDrag = false;
        overlayLoaded = true;
        overlayVisible = true;

        if (addedCount > 0) {
            items = next;
            _persistItems();
            _statPaths(newlyAdded);
        }
    }

    function addDroppedUrls(urls: var) {
        addPaths(urls);
    }

    function addDroppedText(text: string) {
        if (!text)
            return;
        const lines = text.split(/\r?\n/).map(l => l.trim()).filter(l => l.startsWith("file://") || l.startsWith("/"));
        if (lines.length > 0)
            addPaths(lines);
    }

    function removeItem(path: string) {
        const next = items.filter(it => it.path !== path);
        if (next.length === items.length)
            return;
        items = next;
        _persistItems();
        if (items.length === 0)
            hide();
    }

    function clearAll() {
        if (items.length === 0)
            return;
        items = [];
        _persistItems();
        hide();
    }

    function _persistItems() {
        StateService.set("shelf.items", items.map(it => it.path));
    }

    function _loadSavedItems() {
        const saved = StateService.get("shelf.items", []);
        if (!Array.isArray(saved) || saved.length === 0) {
            items = [];
            return;
        }
        const rebuilt = [];
        for (let i = 0; i < saved.length; i++) {
            const p = String(saved[i] || "").trim();
            if (p.startsWith("/"))
                rebuilt.push(_buildEntry(p, false));
        }
        items = rebuilt;
        if (rebuilt.length > 0)
            _statPaths(rebuilt.map(it => it.path));
    }

    // =========================================================================
    // ACTIONS (COPY URI-LIST / OPEN)
    // =========================================================================

    function buildAllUriPayload(): string {
        if (items.length === 0)
            return "";
        return items.map(it => it.url).join("\r\n") + "\r\n";
    }

    function copyAll() {
        if (items.length === 0)
            return;
        const payload = buildAllUriPayload();
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy -t text/uri-list",
            "shelf-copy-all", payload
        ]);
        showToast(items.length === 1 ? "copied" : ("copied " + items.length));
    }

    function copyItem(path: string) {
        if (!path)
            return;
        const payload = _encodeFileUrl(path) + "\r\n";
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy -t text/uri-list",
            "shelf-copy-one", payload
        ]);
        showToast("copied");
    }

    function openItem(path: string) {
        if (!path)
            return;
        Quickshell.execDetached(["xdg-open", path]);
    }

    function showToast(message: string) {
        statusToast = message;
        toastTimer.restart();
    }

    // =========================================================================
    // STAT METADATA CHECKER (PRUNES DELETED FILES + DETECTS DIRECTORIES)
    // =========================================================================

    property var _pendingStatPaths: []

    function _statPaths(paths: var) {
        if (!paths || paths.length === 0)
            return;
        if (statProc.running)
            statProc.running = false;
        const list = [];
        const args = [
            "sh", "-c",
            "for p in \"$@\"; do if [ -d \"$p\" ]; then printf 'D\\n'; elif [ -e \"$p\" ]; then printf 'F\\n'; else printf 'M\\n'; fi; done",
            "shelf-stat"
        ];
        for (let i = 0; i < paths.length; i++) {
            const s = String(paths[i]);
            list.push(s);
            args.push(s);
        }
        _pendingStatPaths = list;
        statProc.command = args;
        statProc.running = true;
    }

    function _applyStatResults(rawOut: string) {
        const paths = _pendingStatPaths;
        if (!paths || paths.length === 0)
            return;
        const lines = rawOut.trim().split(/\r?\n/);
        if (lines.length !== paths.length)
            return;
        const info = {};
        for (let i = 0; i < paths.length; i++) {
            const code = lines[i];
            info[paths[i]] = {
                exists: code === "D" || code === "F",
                isDir: code === "D"
            };
        }
        let changed = false;
        const next = [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            const meta = info[it.path];
            if (!meta) {
                next.push(it);
                continue;
            }
            if (!meta.exists) {
                changed = true;
                continue;
            }
            if (it.isDir !== !!meta.isDir) {
                next.push(_buildEntry(it.path, !!meta.isDir));
                changed = true;
            } else {
                next.push(it);
            }
        }
        if (changed) {
            items = next;
            _persistItems();
        }
    }

    // =========================================================================
    // TIMERS, PROCESSES & STATE SYNC
    // =========================================================================

    Component.onCompleted: {
        if (!StateService.isLoading)
            _loadSavedItems();
    }

    Connections {
        target: StateService
        function onStateLoaded() {
            root._loadSavedItems();
        }
    }

    Timer {
        id: closeDelay
        interval: StateService.get("animations.waterdrop.shelfClose", 320) + 60
        repeat: false
        onTriggered: {
            if (!root.overlayVisible)
                root.overlayLoaded = false;
        }
    }

    Timer {
        id: hoverBridgeTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.barDragHovering && !root.cardDragHovering)
                root.dragHovering = false;
        }
    }

    Timer {
        id: dragLeaveTimer
        interval: 460
        repeat: false
        onTriggered: {
            if (!root.barDragHovering && !root.cardDragHovering) {
                root.dragHovering = false;
                if (root.openedByDrag && root.items.length === 0)
                    root.hide();
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 1400
        repeat: false
        onTriggered: root.statusToast = ""
    }

    Process {
        id: statProc
        stdout: StdioCollector {
            onStreamFinished: root._applyStatResults(text)
        }
    }
}
