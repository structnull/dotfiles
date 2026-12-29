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
    // LIFECYCLE
    // =========================================================================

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

        const idStr = String(captureId);
        const cursorFlag = includeCursor ? "-c" : "";

        // Capture every output to uncompressed PPM in /dev/shm in parallel (~15-25ms)
        // BEFORE any overlay window is created, so pointer hover & popups stay intact.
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
            "mons=$(hyprctl monitors -j 2>/dev/null || echo '[]')",
            "clients=$(hyprctl clients -j 2>/dev/null || echo '[]')",
            "rc=0",
            "for p in $pids; do wait \"$p\" || rc=1; done",
            "if [ \"$rc\" -ne 0 ]; then exit \"$rc\"; fi",
            "printf '{\"monitors\":%s,\"clients\":%s}\n' \"$mons\" \"$clients\""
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
        const now = new Date();
        const pad = n => String(n).padStart(2, "0");
        const stamp = now.getFullYear()
            + pad(now.getMonth() + 1)
            + pad(now.getDate())
            + "_"
            + pad(now.getHours())
            + pad(now.getMinutes())
            + pad(now.getSeconds());
        const savePath = outDir + "/screenshot_" + stamp + ".png";

        const script = [
            "save_path=\"$1\"",
            "mkdir -p \"$(dirname \"$save_path\")\"",
            "out=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' | head -n1)",
            "if [ -n \"$out\" ]; then",
            "  grim -o \"$out\" \"$save_path\" || exit 1",
            "else",
            "  grim \"$save_path\" || exit 1",
            "fi",
            "wl-copy --type image/png < \"$save_path\" >/dev/null 2>&1 || true",
            "notify-send -t 2500 -a Quickshell -i \"$save_path\" 'Screenshot Saved & Copied' \"$(basename \"$save_path\")\" >/dev/null 2>&1 || true"
        ].join("\n");

        Quickshell.execDetached(["sh", "-c", script, "qs-shot-screen", savePath]);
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

        // Fast OCR path: no PNG save/copysave — crop in /dev/shm and copy extracted text directly
        if (chosenMode === "ocr") {
            _pendingShelfPath = "";
            const ocrScript = home + "/.config/quickshell/scripts/qs-ocr.sh";
            cropProcess.exec(["bash", ocrScript, srcPath, cropGeom, String(idToUse)]);
            return;
        }

        const outDir = home + "/Pictures/Screenshots";
        const now = new Date();
        const pad = n => String(n).padStart(2, "0");
        const stamp = now.getFullYear()
            + pad(now.getMonth() + 1)
            + pad(now.getDate())
            + "_"
            + pad(now.getHours())
            + pad(now.getMinutes())
            + pad(now.getSeconds());
        const savePath = outDir + "/screenshot_" + stamp + ".png";

        if (chosenMode === "shelf") {
            _pendingShelfPath = savePath;
        } else {
            _pendingShelfPath = "";
        }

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
            "  if [ \"$mode\" = \"shelf\" ]; then",
            "    notify-send -t 2500 -a Quickshell -i \"$save_path\" 'Screenshot Added to Shelf' \"$(basename \"$save_path\")\" >/dev/null 2>&1 || true",
            "  else",
            "    notify-send -t 2500 -a Quickshell -i \"$save_path\" 'Screenshot Saved & Copied' \"$(basename \"$save_path\")\" >/dev/null 2>&1 || true",
            "  fi",
            "else",
            "  rm -f \"$tmp_png\"",
            "  notify-send -t 2000 -a Quickshell 'Screenshot Copied' \"${geom%%+*}\" >/dev/null 2>&1 || true",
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
    // INTERNAL WINDOW RECT PARSING
    // =========================================================================

    property string _pendingShelfPath: ""

    function _parseHyprLayout(rawJson: string) {
        const result = {};
        let focusedName = "";
        try {
            const parsed = JSON.parse(rawJson);
            const monitors = Array.isArray(parsed.monitors) ? parsed.monitors : [];
            const clients = Array.isArray(parsed.clients) ? parsed.clients : [];

            const monitorByWs = {};
            const monitorMap = {};

            for (let i = 0; i < monitors.length; i++) {
                const m = monitors[i];
                if (!m || !m.name)
                    continue;
                if (m.focused)
                    focusedName = m.name;

                const scale = (m.scale && m.scale > 0) ? m.scale : 1.0;
                const rotated = (m.transform === 1 || m.transform === 3 || m.transform === 5 || m.transform === 7);
                const logicalW = (rotated ? m.height : m.width) / scale;
                const logicalH = (rotated ? m.width : m.height) / scale;

                const info = {
                    name: m.name,
                    x: m.x || 0,
                    y: m.y || 0,
                    w: logicalW,
                    h: logicalH
                };
                monitorMap[m.name] = info;
                result[m.name] = [];

                const hasSpecial = m.specialWorkspace && m.specialWorkspace.name && m.specialWorkspace.name !== "";
                const activeWsId = hasSpecial
                    ? m.specialWorkspace.id
                    : (m.activeWorkspace ? m.activeWorkspace.id : null);
                if (activeWsId !== null && activeWsId !== undefined)
                    monitorByWs[String(activeWsId)] = info;
            }

            // Sort clients so floating & most-recently-focused windows match first on hover
            const visibleClients = clients.filter(c => c && c.mapped && !c.hidden && c.workspace && monitorByWs[String(c.workspace.id)]);
            visibleClients.sort((a, b) => {
                const fa = a.floating ? 1 : 0;
                const fb = b.floating ? 1 : 0;
                if (fa !== fb)
                    return fb - fa;
                return (a.focusHistoryID ?? 9999) - (b.focusHistoryID ?? 9999);
            });

            for (let i = 0; i < visibleClients.length; i++) {
                const c = visibleClients[i];
                const mon = monitorByWs[String(c.workspace.id)];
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
        } catch (e) {
            console.warn("[ScreenshotService] Failed to parse hyprctl layout:", e);
        }

        activeOutput = focusedName;
        screenWindows = result;
    }

    // =========================================================================
    // PROCESSES
    // =========================================================================

    Process {
        id: captureProcess
        stdout: StdioCollector { id: captureOut }
        stderr: StdioCollector { id: captureErr }

        onExited: (code, status) => {
            root.capturing = false;
            if (code === 0 && status === 0) {
                root._parseHyprLayout(captureOut.text);
                root.overlayLoaded = true;
                root.overlayVisible = true;
            } else {
                root.lastError = captureErr.text.trim() || "grim capture failed";
                console.warn("[ScreenshotService]", root.lastError);
                root.cleanupId(root.captureId);
                Quickshell.execDetached(["notify-send", "-u", "critical", "-t", "3000", "-a", "Quickshell", "Screenshot Failed", root.lastError]);
            }
        }
    }

    Process {
        id: cropProcess
        stderr: StdioCollector { id: cropErr }

        onExited: (code, status) => {
            const shelfTarget = root._pendingShelfPath;
            root._pendingShelfPath = "";
            if (code === 0 && status === 0) {
                if (shelfTarget !== "") {
                    ShelfService.addPaths([shelfTarget]);
                }
            } else {
                root.lastError = cropErr.text.trim() || "Failed to crop screenshot";
                console.warn("[ScreenshotService]", root.lastError);
                Quickshell.execDetached(["notify-send", "-u", "critical", "-t", "3000", "-a", "Quickshell", "Screenshot Error", root.lastError]);
            }
        }
    }
}
