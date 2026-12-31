pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services

Singleton {
    id: root

    // =========================================================================
    // PUBLIC STATE
    // =========================================================================

    property bool overlayLoaded: false
    property bool overlayVisible: false
    property bool capturing: false
    property int captureId: 0
    property string mode: "copy" // "copy" | "copysave" | "shelf" | "ocr"
    property bool includeCursor: false
    property var screenWindows: ({}) // { "<output>": [ { x, y, w, h, title, cls } ] }
    property string activeOutput: ""
    property string lastError: ""

    readonly property string captureDir: "/dev/shm"

    function capturePath(screenName: string): string {
        return captureDir + "/qs-shot-" + captureId + "-" + screenName + ".ppm";
    }

    // =========================================================================
    // LIFECYCLE (PRE-OVERLAY GRIM FREEZE + NATIVE HYPRLAND IPC)
    // Captures every output BEFORE any overlay window maps so QuickShell
    // popups, bar menus, and pointer hover states remain intact in screenshots.
    // =========================================================================

    function _timestamp(): string {
        const now = new Date();
        const pad = n => String(n).padStart(2, "0");
        return now.getFullYear()
            + pad(now.getMonth() + 1)
            + pad(now.getDate())
            + "_"
            + pad(now.getHours())
            + pad(now.getMinutes())
            + pad(now.getSeconds());
    }

    function _buildHyprLayoutFromNative() {
        const result = {};
        let focusedName = Hyprland.focusedMonitor?.name ?? "";

        const monitors = Hyprland.monitors?.values ?? [];
        const monitorByWs = {};

        for (let i = 0; i < monitors.length; ++i) {
            const m = monitors[i];
            if (!m || !m.name)
                continue;
            const ipc = m.lastIpcObject ?? ({});
            if (m.focused || ipc.focused)
                focusedName = m.name;

            const scale = (m.scale && m.scale > 0)
                ? m.scale
                : ((ipc.scale && ipc.scale > 0) ? ipc.scale : 1.0);
            const transform = ipc.transform ?? 0;
            const rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
            const rawW = m.width > 0 ? m.width : (ipc.width || 0);
            const rawH = m.height > 0 ? m.height : (ipc.height || 0);
            const logicalW = (rotated ? rawH : rawW) / scale;
            const logicalH = (rotated ? rawW : rawH) / scale;
            const mx = (ipc.x !== undefined) ? ipc.x : (m.x || 0);
            const my = (ipc.y !== undefined) ? ipc.y : (m.y || 0);

            const info = {
                name: m.name,
                x: mx,
                y: my,
                w: logicalW,
                h: logicalH
            };
            result[m.name] = [];

            const specialWs = ipc.specialWorkspace;
            const hasSpecial = specialWs && specialWs.name && specialWs.name !== "";
            const activeWsId = hasSpecial
                ? specialWs.id
                : (m.activeWorkspace ? m.activeWorkspace.id : (ipc.activeWorkspace ? ipc.activeWorkspace.id : null));
            if (activeWsId !== null && activeWsId !== undefined)
                monitorByWs[String(activeWsId)] = info;
        }

        const toplevels = Hyprland.toplevels?.values ?? [];
        const visibleClients = [];
        for (let i = 0; i < toplevels.length; ++i) {
            const top = toplevels[i];
            const c = top?.lastIpcObject;
            if (!c || !c.mapped || c.hidden)
                continue;
            const wsId = top.workspace ? top.workspace.id : (c.workspace ? c.workspace.id : null);
            if (wsId === null || wsId === undefined || !monitorByWs[String(wsId)])
                continue;
            visibleClients.push({ raw: c, wsId: String(wsId) });
        }

        visibleClients.sort((a, b) => {
            const fa = a.raw.floating ? 1 : 0;
            const fb = b.raw.floating ? 1 : 0;
            if (fa !== fb)
                return fb - fa;
            return (a.raw.focusHistoryID ?? 9999) - (b.raw.focusHistoryID ?? 9999);
        });

        for (let i = 0; i < visibleClients.length; ++i) {
            const item = visibleClients[i];
            const c = item.raw;
            const mon = monitorByWs[item.wsId];
            if (!mon || !c.at || !c.size)
                continue;

            const lx = Math.max(0, Math.round(c.at[0] - mon.x));
            const ly = Math.max(0, Math.round(c.at[1] - mon.y));
            const rx = Math.min(Math.round(mon.w), Math.round(c.at[0] + c.size[0] - mon.x));
            const ry = Math.min(Math.round(mon.h), Math.round(c.at[1] + c.size[1] - mon.y));
            const lw = rx - lx;
            const lh = ry - ly;

            if (lw > 8 && lh > 8) {
                result[mon.name].push({
                    x: lx,
                    y: ly,
                    w: lw,
                    h: lh,
                    cls: c.class || "",
                    title: c.title || ""
                });
            }
        }

        activeOutput = focusedName;
        screenWindows = result;
    }

    function start(requestedMode: string) {
        if (capturing)
            return;
        if (overlayLoaded || overlayVisible) {
            cancel();
            return;
        }

        const nextMode = (requestedMode === "copysave" || requestedMode === "save")
            ? "copysave"
            : (requestedMode === "shelf"
                ? "shelf"
                : (requestedMode === "ocr" ? "ocr" : "copy"));

        mode = nextMode;
        lastError = "";
        capturing = true;
        captureId += 1;
        screenWindows = ({});
        activeOutput = "";

        const screens = Quickshell.screens;
        const names = [];
        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name)
                names.push(screens[i].name);
        }

        if (names.length === 0) {
            capturing = false;
            lastError = "No screens available to capture.";
            return;
        }

        // Refresh native Hyprland monitors/toplevels in parallel with grim
        // (eliminates hyprctl monitors -j, hyprctl clients -j, and jq forks).
        Hyprland.refreshMonitors();
        Hyprland.refreshToplevels();

        const idStr = String(captureId);
        const cursorFlag = includeCursor ? "-c" : "";

        const script = [
            "id=\"$1\"; shift",
            "cflag=\"$1\"; shift",
            "pids=\"\"",
            "for out in \"$@\"; do",
            "  if [ -n \"$cflag\" ]; then",
            "    grim -c -t ppm -o \"$out\" \"/dev/shm/qs-shot-${id}-${out}.ppm\" &",
            "  else",
            "    grim -t ppm -o \"$out\" \"/dev/shm/qs-shot-${id}-${out}.ppm\" &",
            "  fi",
            "  pids=\"$pids $!\"",
            "done",
            "rc=0",
            "for p in $pids; do wait \"$p\" || rc=1; done",
            "exit \"$rc\""
        ].join("\n");

        captureProcess.exec(["sh", "-c", script, "qs-shot-capture", idStr, cursorFlag].concat(names));
    }

    function toggle(requestedMode: string) {
        if (overlayLoaded || overlayVisible)
            cancel();
        else
            start(requestedMode || "copy");
    }

    function setMode(nextMode: string) {
        if (nextMode === "copy" || nextMode === "copysave" || nextMode === "shelf" || nextMode === "ocr")
            mode = nextMode;
    }

    function captureScreen() {
        const home = Quickshell.env("HOME") || "";
        const outDir = home + "/Pictures/Screenshots";
        const savePath = outDir + "/screenshot_" + _timestamp() + ".png";
        const focusedOut = Hyprland.focusedMonitor?.name ?? "";

        const script = [
            "save_path=\"$1\"",
            "out=\"$2\"",
            "mkdir -p \"$(dirname \"$save_path\")\"",
            "if [ -n \"$out\" ]; then",
            "  grim -o \"$out\" \"$save_path\" || exit 1",
            "else",
            "  grim \"$save_path\" || exit 1",
            "fi",
            "wl-copy --type image/png < \"$save_path\" >/dev/null 2>&1 || true"
        ].join("\n");

        _screenShotMeta = {
            savePath: savePath,
            fileName: savePath.split("/").pop()
        };
        screenShotProcess.exec(["sh", "-c", script, "qs-shot-screen", savePath, focusedOut]);
    }

    function cancel() {
        const idToClean = captureId;
        overlayVisible = false;
        overlayLoaded = false;
        screenWindows = ({});
        cleanupId(idToClean);
    }

    function commitCrop(screenName: string, px: int, py: int, pw: int, ph: int) {
        if (pw < 2 || ph < 2 || !screenName) {
            cancel();
            return;
        }

        const idToUse = captureId;
        const srcPath = captureDir + "/qs-shot-" + idToUse + "-" + screenName + ".ppm";
        const cropGeom = pw + "x" + ph + "+" + px + "+" + py;
        const chosenMode = mode;

        // Close overlay immediately so desktop feels instant
        overlayVisible = false;
        overlayLoaded = false;
        screenWindows = ({});

        const home = Quickshell.env("HOME") || "";

        if (chosenMode === "ocr") {
            _activeCropMeta = { mode: "ocr", savePath: "", fileName: "", pixelDims: pw + "×" + ph };
            const ocrScript = home + "/.config/quickshell/scripts/qs-ocr.sh";
            cropProcess.exec(["sh", "-c", "QS_INTERNAL_NOTIFY=1 exec bash \"$1\" \"$2\" \"$3\" \"$4\"",
                "qs-shot-ocr", ocrScript, srcPath, cropGeom, String(idToUse)]);
            return;
        }

        const outDir = home + "/Pictures/Screenshots";
        const savePath = outDir + "/screenshot_" + _timestamp() + ".png";
        const fileName = savePath.split("/").pop();

        _activeCropMeta = {
            mode: chosenMode,
            savePath: (chosenMode === "copysave" || chosenMode === "shelf") ? savePath : "",
            fileName: fileName,
            pixelDims: pw + "×" + ph
        };

        const script = [
            "src=\"$1\"",
            "geom=\"$2\"",
            "mode=\"$3\"",
            "save_path=\"$4\"",
            "id=\"$5\"",
            "tmp_png=\"/dev/shm/qs-shot-out-${id}-$$.png\"",
            "if ! magick \"$src\" -crop \"$geom\" +repage \"$tmp_png\"; then",
            "  rm -f \"$tmp_png\" /dev/shm/qs-shot-\"${id}\"-*.ppm",
            "  exit 1",
            "fi",
            "wl-copy --type image/png < \"$tmp_png\" >/dev/null 2>&1 || true",
            "if [ \"$mode\" = \"copysave\" ] || [ \"$mode\" = \"shelf\" ]; then",
            "  mkdir -p \"$(dirname \"$save_path\")\"",
            "  mv -f \"$tmp_png\" \"$save_path\"",
            "else",
            "  rm -f \"$tmp_png\"",
            "fi",
            "rm -f /dev/shm/qs-shot-\"${id}\"-*.ppm"
        ].join("\n");

        cropProcess.exec(["sh", "-c", script, "qs-shot-crop", srcPath, cropGeom, chosenMode, savePath, String(idToUse)]);
    }

    function cleanupId(idNum: int) {
        if (idNum <= 0)
            return;
        Quickshell.execDetached(["sh", "-c", "rm -f /dev/shm/qs-shot-\"$1\"-*.ppm", "qs-shot-clean", String(idNum)]);
    }

    // =========================================================================
    // PROCESSES
    // =========================================================================

    property var _activeCropMeta: null
    property var _screenShotMeta: null

    Process {
        id: captureProcess
        stderr: StdioCollector { id: captureErr }

        onExited: (code, status) => {
            root.capturing = false;
            if (code === 0 && status === 0) {
                root._buildHyprLayoutFromNative();
                root.overlayLoaded = true;
                root.overlayVisible = true;
            } else {
                root.lastError = captureErr.text.trim() || "grim capture failed";
                console.warn("[ScreenshotService]", root.lastError);
                root.cleanupId(root.captureId);
                NotificationService.postInternal({
                    appName: "Quickshell",
                    summary: "Screenshot Failed",
                    body: root.lastError,
                    urgency: 2,
                    timeoutMs: 3000
                });
            }
        }
    }

    Process {
        id: cropProcess
        stdout: StdioCollector { id: cropOut }
        stderr: StdioCollector { id: cropErr }

        onExited: (code, status) => {
            const meta = root._activeCropMeta;
            root._activeCropMeta = null;
            if (code === 0 && status === 0) {
                if (!meta)
                    return;
                if (meta.mode === "ocr") {
                    const raw = cropOut.text.trim();
                    const lines = raw.split("\n");
                    const last = lines[lines.length - 1] || "";
                    if (last.startsWith("OCR_OK\t")) {
                        const parts = last.split("\t");
                        const engine = parts[1] || "ocr";
                        const preview = parts.slice(2).join("\t");
                        NotificationService.postInternal({
                            appName: "Quickshell",
                            summary: "OCR Copied (" + engine + ")",
                            body: preview,
                            timeoutMs: 2500
                        });
                    } else if (last.startsWith("OCR_EMPTY\t")) {
                        const engine = last.split("\t")[1] || "ocr";
                        NotificationService.postInternal({
                            appName: "Quickshell",
                            summary: "OCR (" + engine + ")",
                            body: "No text detected",
                            timeoutMs: 2000
                        });
                    }
                } else if (meta.mode === "shelf" && meta.savePath !== "") {
                    ShelfService.addPaths([meta.savePath]);
                    NotificationService.postInternal({
                        appName: "Quickshell",
                        summary: "Screenshot Added to Shelf",
                        body: meta.fileName,
                        image: meta.savePath,
                        timeoutMs: 2500
                    });
                } else if (meta.mode === "copysave" && meta.savePath !== "") {
                    NotificationService.postInternal({
                        appName: "Quickshell",
                        summary: "Screenshot Saved & Copied",
                        body: meta.fileName,
                        image: meta.savePath,
                        timeoutMs: 2500
                    });
                } else {
                    NotificationService.postInternal({
                        appName: "Quickshell",
                        summary: "Screenshot Copied",
                        body: meta.pixelDims,
                        timeoutMs: 2000
                    });
                }
            } else {
                root.lastError = cropErr.text.trim() || "Failed to crop screenshot";
                console.warn("[ScreenshotService]", root.lastError);
                NotificationService.postInternal({
                    appName: "Quickshell",
                    summary: "Screenshot Error",
                    body: root.lastError,
                    urgency: 2,
                    timeoutMs: 3000
                });
            }
        }
    }

    Process {
        id: screenShotProcess
        stderr: StdioCollector { id: screenErr }

        onExited: (code, status) => {
            const meta = root._screenShotMeta;
            root._screenShotMeta = null;
            if (code === 0 && status === 0 && meta) {
                NotificationService.postInternal({
                    appName: "Quickshell",
                    summary: "Screenshot Saved & Copied",
                    body: meta.fileName,
                    image: meta.savePath,
                    timeoutMs: 2500
                });
            } else if (code !== 0 || status !== 0) {
                const err = screenErr.text.trim() || "Screen capture failed";
                NotificationService.postInternal({
                    appName: "Quickshell",
                    summary: "Screenshot Failed",
                    body: err,
                    urgency: 2,
                    timeoutMs: 3000
                });
            }
        }
    }
}
