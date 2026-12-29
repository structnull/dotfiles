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

    function _clearDragHoverState() {
        hoverBridgeTimer.stop();
        dragLeaveTimer.stop();
        barDragHovering = false;
        cardDragHovering = false;
        dragHovering = false;
    }

    function acceptsDrag(drag): bool {
        if (!drag || draggingOut)
            return false;
        if (drag.hasUrls)
            return true;
        const fmts = drag.formats || [];
        for (let i = 0; i < fmts.length; i++) {
            const f = String(fmts[i] || "").toLowerCase();
            if (f.indexOf("uri-list") !== -1
                || f.indexOf("urilist") !== -1
                || f.indexOf("copied-files") !== -1
                || f === "codefiles"
                || f === "resourceurls") {
                return true;
            }
        }
        return false;
    }

    function acceptDragEvent(drag) {
        if (!drag)
            return;
        if ((drag.supportedActions & Qt.CopyAction) !== 0)
            drag.accept(Qt.CopyAction);
        else
            drag.acceptProposedAction();
    }

    function _parseJsonPaths(raw: string): var {
        if (!raw || !raw.trim())
            return [];
        try {
            const parsed = JSON.parse(raw);
            if (Array.isArray(parsed))
                return parsed.map(v => String(v || ""));
        } catch (e) {
            // Fall through to line-based parsing
        }
        return raw.split(/\r?\n/);
    }

    function _extractPathsFromDrop(drop): var {
        const rawList = [];
        if (!drop)
            return rawList;

        if (drop.hasUrls && drop.urls && drop.urls.length > 0) {
            for (let i = 0; i < drop.urls.length; i++)
                rawList.push(String(drop.urls[i]));
        }

        if (typeof drop.getDataAsString === "function") {
            const fmts = drop.formats || [];
            const seenFmt = {};
            for (let i = 0; i < fmts.length; i++) {
                const fmt = String(fmts[i] || "");
                const lower = fmt.toLowerCase();
                if (seenFmt[lower])
                    continue;
                if (lower.indexOf("uri-list") !== -1
                    || lower.indexOf("urilist") !== -1
                    || lower.indexOf("copied-files") !== -1) {
                    seenFmt[lower] = true;
                    const data = drop.getDataAsString(fmt);
                    if (data && data.trim().length > 0) {
                        const lines = data.split(/\r?\n/);
                        for (let j = 0; j < lines.length; j++)
                            rawList.push(lines[j]);
                    }
                } else if (lower === "resourceurls" || lower === "codefiles") {
                    seenFmt[lower] = true;
                    const data = drop.getDataAsString(fmt);
                    const parsed = _parseJsonPaths(data);
                    for (let j = 0; j < parsed.length; j++)
                        rawList.push(parsed[j]);
                }
            }

            if (rawList.length === 0) {
                const uriList = drop.getDataAsString("text/uri-list");
                if (uriList && uriList.trim().length > 0) {
                    const lines = uriList.split(/\r?\n/);
                    for (let j = 0; j < lines.length; j++)
                        rawList.push(lines[j]);
                }
            }
        }

        const decoded = [];
        const seenPath = {};
        for (let i = 0; i < rawList.length; i++) {
            const p = _decodeFileUrl(rawList[i]);
            if (p && !seenPath[p]) {
                seenPath[p] = true;
                decoded.push(p);
            }
        }

        if (decoded.length === 0 && drop.hasText && drop.text) {
            const textLines = String(drop.text).split(/\r?\n/);
            for (let i = 0; i < textLines.length; i++) {
                const p = _decodeFileUrl(textLines[i]);
                if (p && !seenPath[p]) {
                    seenPath[p] = true;
                    decoded.push(p);
                }
            }
        }

        return decoded;
    }

    function handleDrop(drop): bool {
        if (!drop || draggingOut) {
            if (drop)
                drop.accepted = false;
            return false;
        }

        const paths = _extractPathsFromDrop(drop);
        const added = paths.length > 0 ? addPaths(paths) : 0;

        if (added > 0) {
            acceptDragEvent(drop);
            return true;
        }

        // Always clear drag-hover state on drop (Qt does not emit onExited after onDropped).
        _clearDragHoverState();

        // If dropped path(s) are already staged on the shelf, keep shelf open cleanly.
        if (paths.length > 0 && items.length > 0) {
            for (let i = 0; i < paths.length; i++) {
                for (let j = 0; j < items.length; j++) {
                    if (items[j].path === paths[i]) {
                        openedByDrag = false;
                        acceptDragEvent(drop);
                        return true;
                    }
                }
            }
        }

        drop.accepted = false;
        if (items.length === 0)
            hide();
        return false;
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
        if (!str || str.startsWith("#"))
            return "";
        if (str.length >= 2 && ((str.startsWith("\"") && str.endsWith("\"")) || (str.startsWith("'") && str.endsWith("'"))))
            str = str.slice(1, -1).trim();
        if (str.startsWith("file://localhost/")) {
            str = str.slice("file://localhost".length);
        } else if (str.startsWith("file:///")) {
            str = str.slice("file://".length);
        } else if (str.startsWith("file://")) {
            const rest = str.slice("file://".length);
            const slashIdx = rest.indexOf("/");
            if (slashIdx <= 0)
                return "";
            if (rest.slice(0, slashIdx).toLowerCase() !== "localhost")
                return "";
            str = rest.slice(slashIdx);
        } else if (str.startsWith("desktop:/")) {
            const home = Quickshell.env("HOME");
            if (!home)
                return "";
            const rel = str.replace(/^desktop:\/+/, "");
            str = rel ? (home + "/Desktop/" + rel) : (home + "/Desktop");
        } else if (!str.startsWith("/") || str.startsWith("//")) {
            return "";
        }
        try {
            str = decodeURIComponent(str);
        } catch (e) {
            // Keep raw string if malformed percent encoding
        }
        if (!str.startsWith("/"))
            return "";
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

    function addPaths(rawPaths: var): int {
        if (!rawPaths || rawPaths.length === 0)
            return 0;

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

        if (addedCount > 0) {
            _clearDragHoverState();
            openedByDrag = false;
            overlayLoaded = true;
            overlayVisible = true;
            items = next;
            _persistItems();
            _statPaths(newlyAdded);
        }

        return addedCount;
    }

    function addDroppedUrls(urls: var): int {
        const added = addPaths(urls);
        if (added === 0) {
            _clearDragHoverState();
            if (items.length === 0)
                hide();
        }
        return added;
    }

    function addDroppedText(text: string): int {
        if (!text) {
            _clearDragHoverState();
            if (items.length === 0)
                hide();
            return 0;
        }
        const lines = text.split(/\r?\n/).map(l => _decodeFileUrl(l)).filter(p => p.length > 0);
        const added = lines.length > 0 ? addPaths(lines) : 0;
        if (added === 0) {
            _clearDragHoverState();
            if (items.length === 0)
                hide();
        }
        return added;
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
        const trimmed = String(rawOut || "").trim();
        if (!trimmed)
            return;
        const lines = trimmed.split(/\r?\n/);
        if (lines.length !== paths.length)
            return;
        const info = {};
        for (let i = 0; i < paths.length; i++) {
            const code = lines[i];
            if (code !== "D" && code !== "F" && code !== "M")
                continue;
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
            if (items.length === 0 && overlayVisible && !isDropActive)
                hide();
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
