pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    // ========================================================================
    // CPU PROPERTIES
    // ========================================================================

    readonly property int cpuUsage: internal.cpuUsage
    readonly property int cpuTemp: internal.cpuTemp
    readonly property var cpuCoreUsages: internal.cpuCoreUsages
    readonly property var cpuHistory: internal.cpuHistory
    readonly property string loadAverage: internal.loadAverage
    property bool active: false
    property int visibleWindows: 0

    function acquireWindow() {
        visibleWindows++;
        if (visibleWindows === 1)
            active = true;
    }

    function releaseWindow() {
        visibleWindows = Math.max(0, visibleWindows - 1);
        if (visibleWindows === 0)
            active = false;
    }

    // ========================================================================
    // PROCESS MONITORING PROPERTIES
    // ========================================================================

    readonly property var topProcesses: internal.topProcesses
    property string processSortBy: "cpu" // "cpu" | "mem"
    property bool procsActive: false
    property int visibleProcsConsumers: 0

    function acquireProcs() {
        visibleProcsConsumers++;
        if (visibleProcsConsumers === 1)
            procsActive = true;
    }

    function releaseProcs() {
        visibleProcsConsumers = Math.max(0, visibleProcsConsumers - 1);
        if (visibleProcsConsumers === 0)
            procsActive = false;
    }

    function setProcessSort(mode) {
        if (mode !== "cpu" && mode !== "mem")
            return;
        if (processSortBy === mode)
            return;
        processSortBy = mode;
        if (internal.lastComputedProcs.length > 0)
            root._applyProcessSort();
        if (root.active && root.procsActive)
            _readProcesses(false);
    }

    onProcsActiveChanged: {
        if (procsActive && active) {
            internal.prevProcTicks = ({});
            internal.prevProcUptimeSec = 0;
            _readProcesses(true);
            initialProcsDeltaTimer.restart();
        } else if (!procsActive) {
            initialProcsDeltaTimer.stop();
            updateProcs.running = false;
            internal.prevProcTicks = ({});
            internal.prevProcUptimeSec = 0;
            internal.lastComputedProcs = [];
        }
    }

    // ========================================================================
    // GPU PROPERTIES
    // ========================================================================

    readonly property int gpuUsage: internal.gpuUsage
    readonly property int gpuTemp: internal.gpuTemp
    readonly property bool gpuUsageKnown: internal.gpuUsageKnown
    readonly property bool gpuTempKnown: internal.gpuTempKnown
    readonly property string gpuType: internal.gpuType // "nvidia", "amd", "intel", "unknown"
    property bool gpuMonitorEnabled: StateService.get("gpuMonitor.enabled", false)

    Connections {
        target: StateService
        function onStateLoaded() {
            root.gpuMonitorEnabled = StateService.get("gpuMonitor.enabled", false);
        }
    }

    function toggleGpuMonitor() {
        gpuMonitorEnabled = !gpuMonitorEnabled;
        StateService.set("gpuMonitor.enabled", gpuMonitorEnabled);
    }

    onGpuMonitorEnabledChanged: {
        internal.gpuUsageKnown = false;
        internal.gpuTempKnown = false;
        if (!gpuMonitorEnabled) {
            internal.gpuUsage = 0;
            internal.gpuTemp = 0;
        } else if (internal.gpuType !== "unknown") {
            _triggerGpuUpdate();
        }
    }

    function _triggerGpuUpdate() {
        if (!active || !gpuMonitorEnabled)
            return;
        if (internal.gpuType === "amd") {
            if (gpuUsagePath !== "")
                gpuUsageFile.reload();
            if (gpuTempPath !== "")
                gpuTempFile.reload();
        } else if (internal.gpuType === "intel") {
            if (gpuTempPath !== "")
                gpuTempFile.reload();
        }
    }

    // ========================================================================
    // RAM & SWAP PROPERTIES
    // ========================================================================

    readonly property int ramUsage: internal.ramUsage
    readonly property string ramUsed: internal.ramUsed   // GiB, e.g. "5.2"
    readonly property string ramTotal: internal.ramTotal  // GiB, e.g. "15.8"

    readonly property int swapUsage: internal.swapUsage
    readonly property string swapUsed: internal.swapUsed
    readonly property string swapTotal: internal.swapTotal
    readonly property bool hasSwap: internal.hasSwap

    // ========================================================================
    // DISK PROPERTIES
    // ========================================================================

    readonly property int diskUsage: internal.diskUsage
    readonly property string diskUsed: internal.diskUsed   // GiB
    readonly property string diskTotal: internal.diskTotal  // GiB

    // ========================================================================
    // NETWORK PROPERTIES
    // ========================================================================

    readonly property string networkDown: internal.networkDown // e.g. "1.2 MB/s"
    readonly property string networkUp: internal.networkUp     // e.g. "340 KB/s"

    // ========================================================================
    // UPTIME
    // ========================================================================

    readonly property string uptime: internal.uptime // e.g. "2d 5h" or "3h 12m"

    // ========================================================================
    // INTERNAL STATE
    // ========================================================================

    QtObject {
        id: internal

        // CPU
        property int cpuUsage: 0
        property int cpuTemp: 0
        property var cpuCoreUsages: []
        property var cpuHistory: []
        property string loadAverage: "0.00 · 0.00 · 0.00"

        // GPU
        property int gpuUsage: 0
        property int gpuTemp: 0
        property bool gpuUsageKnown: false
        property bool gpuTempKnown: false
        property string nvidiaId: ""
        property string gpuType: "unknown"

        // CPU calculation state
        property real prevTotal: 0
        property real prevIdle: 0
        property var prevCoreTotals: []
        property var prevCoreIdles: []

        // RAM & Swap
        property int ramUsage: 0
        property string ramUsed: "0.0"
        property string ramTotal: "0.0"
        property int swapUsage: 0
        property string swapUsed: "0.0"
        property string swapTotal: "0.0"
        property bool hasSwap: false

        // Disk
        property int diskUsage: 0
        property string diskUsed: "0.0"
        property string diskTotal: "0.0"
        property double lastDiskSampleMs: 0

        // Network
        property string networkDown: "0 B/s"
        property string networkUp: "0 B/s"
        property var previousInterfaces: new Map()
        property double prevNetworkSampleMs: 0

        // Uptime
        property string uptime: "0m"

        // Processes
        property var topProcesses: []
        property var procBuffer: []
        property var lastComputedProcs: []
        property var prevProcTicks: ({})
        property double prevProcUptimeSec: 0
        property double currentProcUptimeSec: 0
        property int procClkTck: 100
        property int procPageSize: 4096

        // Sensor detection state
        property bool sensorsDetected: false
    }

    // ========================================================================
    // INITIALIZATION
    // ========================================================================

    property string cpuTempPath: ""
    property string gpuUsagePath: ""
    property string gpuTempPath: ""

    onActiveChanged: {
        internal.prevNetworkSampleMs = 0;
        internal.previousInterfaces = new Map();
        internal.prevTotal = 0;
        internal.prevIdle = 0;
        internal.prevCoreTotals = [];
        internal.prevCoreIdles = [];
        if (active) {
            triggerFullUpdate();
            initialDeltaTimer.restart();
            if (procsActive) {
                internal.prevProcTicks = ({});
                internal.prevProcUptimeSec = 0;
                _readProcesses(true);
                initialProcsDeltaTimer.restart();
            }
        } else {
            initialDeltaTimer.stop();
            initialProcsDeltaTimer.stop();
            updateProcs.running = false;
            internal.prevProcTicks = ({});
            internal.prevProcUptimeSec = 0;
            internal.lastComputedProcs = [];
        }
    }

    function triggerFullUpdate() {
        if (!internal.sensorsDetected && !detectSensors.running) {
            internal.sensorsDetected = true;
            detectSensors.running = true;
        }
        cpuFile.reload();
        memFile.reload();
        loadAvgFile.reload();
        networkFile.reload();
        uptimeFile.reload();
        if (cpuTempPath !== "")
            cpuTempFile.reload();
        if (gpuMonitorEnabled)
            _triggerGpuUpdate();
        const nowMs = Date.now();
        if (internal.diskTotal === "0.0" || (nowMs - internal.lastDiskSampleMs) >= 30000) {
            internal.lastDiskSampleMs = nowMs;
            updateDisk.running = true;
        }
    }

    // ========================================================================
    // UPDATE TIMERS
    // ========================================================================

    // Fast one-shot delta tick on open so CPU% and Network populate quickly
    // after the initial preload baseline instead of waiting a full 1s / 4s.
    Timer {
        id: initialDeltaTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (!root.active)
                return;
            cpuFile.reload();
            networkFile.reload();
        }
    }

    Timer {
        interval: 1000
        running: root.active
        repeat: true
        onTriggered: root._readCpuStats()
    }

    Timer {
        interval: 4000
        running: root.active
        repeat: true
        onTriggered: {
            root._readCoreStats();

            if (root.gpuMonitorEnabled) {
                root._triggerGpuUpdate();
            }
        }
    }

    // Disk and uptime update less frequently
    Timer {
        interval: 60000
        running: root.active
        repeat: true
        onTriggered: {
            updateDisk.running = true;
            uptimeFile.reload();
        }
    }

    // Fast follow-up snapshot so live interval %CPU populates in ~450ms on open
    Timer {
        id: initialProcsDeltaTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (root.active && root.procsActive)
                root._readProcesses(false);
        }
    }

    // Top processes only polled while both window and procs view are active
    Timer {
        interval: 2000
        running: root.active && root.procsActive
        repeat: true
        onTriggered: root._readProcesses(false)
    }

    // ========================================================================
    // HELPER FUNCTIONS
    // ========================================================================

    function _formatBytes(bytes) {
        if (bytes >= 1073741824) {
            return (bytes / 1073741824).toFixed(1) + " GB/s";
        } else if (bytes >= 1048576) {
            return (bytes / 1048576).toFixed(1) + " MB/s";
        } else if (bytes >= 1024) {
            return (bytes / 1024).toFixed(0) + " KB/s";
        }
        return bytes.toFixed(0) + " B/s";
    }

    function _formatGiB(bytes) {
        return (bytes / 1073741824).toFixed(1);
    }

    function _formatRssKb(kb) {
        if (kb >= 1048576)
            return (kb / 1048576).toFixed(1) + " GB";
        if (kb >= 1024)
            return Math.round(kb / 1024) + " MB";
        return kb + " KB";
    }

    function _applyProcessSort() {
        const list = internal.lastComputedProcs.slice();
        if (root.processSortBy === "mem") {
            list.sort((a, b) => (b.rssKb - a.rssKb) || (b.cpu - a.cpu));
        } else {
            list.sort((a, b) => (b.cpu - a.cpu) || (b.rssKb - a.rssKb));
        }
        internal.topProcesses = list.slice(0, 6);
    }

    function _readProcesses(restartIfRunning) {
        if (!root.active || !root.procsActive)
            return;
        if (updateProcs.running) {
            if (!restartIfRunning)
                return;
            updateProcs.running = false;
        }
        internal.procBuffer = [];
        internal.currentProcUptimeSec = 0;
        updateProcs.running = true;
    }

    // ========================================================================
    // GPU DETECTION
    // ========================================================================

    // Discover sensor paths once; all recurring reads below stay in-process.
    Process {
        id: detectSensors
        command: ["bash", "-c", `
            printf 'pagesize %s\\n' "$(getconf PAGESIZE 2>/dev/null || echo 4096)"
            printf 'clktck %s\\n' "$(getconf CLK_TCK 2>/dev/null || echo 100)"
            cpu_temp=""
            for zone in /sys/class/thermal/thermal_zone*/temp; do
                [ -f "$zone" ] || continue
                IFS= read -r type < "\${zone%/temp}/type"
                case "$type" in
                    *cpu*|*x86_pkg*|*coretemp*) [ -n "$cpu_temp" ] || cpu_temp="$zone" ;;
                esac
            done
            if [ -z "$cpu_temp" ]; then
                for hwmon in /sys/class/hwmon/hwmon*; do
                    [ -f "$hwmon/name" ] || continue
                    IFS= read -r name < "$hwmon/name"
                    case "$name" in
                        k10temp|coretemp|zenpower) cpu_temp="$hwmon/temp1_input"; break ;;
                    esac
                done
            fi
            [ -n "$cpu_temp" ] || cpu_temp=/sys/class/thermal/thermal_zone0/temp
            printf 'cpu %s\n' "$cpu_temp"
            for card in /sys/class/drm/card*/device; do
                [ -f "$card/vendor" ] || continue
                IFS= read -r vendor < "$card/vendor"
                if [ "$vendor" = 0x10de ] && command -v nvidia-smi >/dev/null; then
                    printf '%s\\n' 'gpu nvidia' "nvidia $(basename "$(readlink -f "$card")")"
                    exit
                fi
            done
            for card in /sys/class/drm/card*/device; do
                [ -f "$card/vendor" ] || continue
                IFS= read -r vendor < "$card/vendor"
                if [ "$vendor" = 0x1002 ] && [ -f "$card/gpu_busy_percent" ]; then
                    printf 'gpu amd\\nusage %s\\n' "$card/gpu_busy_percent"
                    for temp in "$card"/hwmon/hwmon*/temp1_input; do
                        [ -f "$temp" ] && { printf 'temp %s\\n' "$temp"; break; }
                    done
                    exit
                fi
            done
            for card in /sys/class/drm/card*/device; do
                [ -f "$card/vendor" ] || continue
                IFS= read -r vendor < "$card/vendor"
                if [ "$vendor" = 0x8086 ]; then
                    printf 'gpu intel\\n'
                    for temp in "$card"/hwmon/hwmon*/temp1_input; do
                        [ -f "$temp" ] && { printf 'temp %s\\n' "$temp"; break; }
                    done
                    exit
                fi
            done
            printf 'gpu unknown\\n'
        `]
        stdout: SplitParser {
            onRead: data => {
                const split = data.indexOf(" ");
                const key = data.slice(0, split);
                const value = data.slice(split + 1).trim();
                if (key === "cpu") root.cpuTempPath = value;
                else if (key === "pagesize") internal.procPageSize = parseInt(value, 10) || 4096;
                else if (key === "clktck") internal.procClkTck = parseInt(value, 10) || 100;
                else if (key === "usage") root.gpuUsagePath = value;
                else if (key === "temp") root.gpuTempPath = value;
                else if (key === "gpu") internal.gpuType = value;
                else if (key === "nvidia") internal.nvidiaId = value;
            }
        }
        onExited: {
            if (root.active) {
                if (root.cpuTempPath !== "")
                    cpuTempFile.reload();
                if (root.gpuMonitorEnabled)
                    root._triggerGpuUpdate();
            }
        }
    }

    function _parseCpuTotals(parts, offset) {
        const user = parseFloat(parts[offset]) || 0;
        const nice = parseFloat(parts[offset + 1]) || 0;
        const system = parseFloat(parts[offset + 2]) || 0;
        const idle = parseFloat(parts[offset + 3]) || 0;
        const iowait = parseFloat(parts[offset + 4]) || 0;
        const irq = parseFloat(parts[offset + 5]) || 0;
        const softirq = parseFloat(parts[offset + 6]) || 0;
        const steal = parseFloat(parts[offset + 7]) || 0;

        return {
            total: user + nice + system + idle + iowait + irq + softirq + steal,
            idleTime: idle + iowait
        };
    }

    function _applyCpuSnapshot(parts) {
        const offset = parts[1] === "cpu" ? 2 : 1;
        if (parts.length < offset + 8)
            return;

        const sample = _parseCpuTotals(parts, offset);

        if (internal.prevTotal > 0) {
            const totalDiff = sample.total - internal.prevTotal;
            const idleDiff = sample.idleTime - internal.prevIdle;

            if (totalDiff > 0) {
                const usage = Math.round(((totalDiff - idleDiff) / totalDiff) * 100);
                const clamped = Math.max(0, Math.min(100, usage));
                internal.cpuUsage = clamped;

                const nextHistory = internal.cpuHistory.slice(-23);
                nextHistory.push(clamped);
                internal.cpuHistory = nextHistory;
            }
        }

        internal.prevTotal = sample.total;
        internal.prevIdle = sample.idleTime;
    }

    function _applyProcStat(data) {
        const nextTotals = [];
        const nextIdles = [];
        const nextUsages = [];
        const prevTotals = internal.prevCoreTotals;
        const prevIdles = internal.prevCoreIdles;
        const prevUsages = internal.cpuCoreUsages;
        let hasPrevCores = false;
        let pos = 0;
        const len = data.length;

        // Parse only leading cpu/cpuN lines, skipping the multi-KB intr/softirq tail.
        while (pos < len) {
            let nl = data.indexOf("\n", pos);
            if (nl < 0)
                nl = len;
            const line = data.slice(pos, nl).trim();
            pos = nl + 1;

            if (!line.startsWith("cpu")) {
                if (nextTotals.length > 0 || internal.prevTotal > 0)
                    break;
                continue;
            }

            const parts = line.split(/\s+/);
            if (parts[0] === "cpu") {
                _applyCpuSnapshot(parts);
                continue;
            }

            if (!/^cpu\d+$/.test(parts[0]) || parts.length < 9)
                continue;

            const coreIdx = nextTotals.length;
            const sample = _parseCpuTotals(parts, 1);
            nextTotals.push(sample.total);
            nextIdles.push(sample.idleTime);

            if (coreIdx < prevTotals.length && prevTotals[coreIdx] > 0) {
                hasPrevCores = true;
                const totalDiff = sample.total - prevTotals[coreIdx];
                const idleDiff = sample.idleTime - prevIdles[coreIdx];
                if (totalDiff > 0) {
                    const usage = Math.round(((totalDiff - idleDiff) / totalDiff) * 100);
                    nextUsages.push(Math.max(0, Math.min(100, usage)));
                } else {
                    nextUsages.push(coreIdx < prevUsages.length ? prevUsages[coreIdx] : 0);
                }
            } else {
                nextUsages.push(coreIdx < prevUsages.length ? prevUsages[coreIdx] : 0);
            }
        }

        internal.prevCoreTotals = nextTotals;
        internal.prevCoreIdles = nextIdles;

        if (nextTotals.length > 0 && (hasPrevCores || internal.cpuCoreUsages.length !== nextTotals.length))
            internal.cpuCoreUsages = nextUsages;
    }

    function _applyRamSnapshot(parts) {
        if (parts.length < 3)
            return;

        const total = parseFloat(parts[1]);
        const used = parseFloat(parts[2]);
        if (total > 0) {
            internal.ramUsage = Math.round((used / total) * 100);
            internal.ramUsed = root._formatGiB(used);
            internal.ramTotal = root._formatGiB(total);
        }
    }

    function _applySwapSnapshot(totalBytes, usedBytes) {
        if (totalBytes > 0) {
            internal.hasSwap = true;
            internal.swapUsage = Math.max(0, Math.min(100, Math.round((usedBytes / totalBytes) * 100)));
            internal.swapUsed = root._formatGiB(usedBytes);
            internal.swapTotal = root._formatGiB(totalBytes);
        } else {
            internal.hasSwap = false;
            internal.swapUsage = 0;
            internal.swapUsed = "0.0";
            internal.swapTotal = "0.0";
        }
    }

    function _applyNetworkSnapshot(interfaces) {
        const nowMs = networkClock.elapsedMs();
        if (internal.prevNetworkSampleMs > 0) {
            let rx = 0;
            let tx = 0;
            for (const [name, counters] of interfaces) {
                const previous = internal.previousInterfaces.get(name);
                if (previous) {
                    rx += Math.max(0, counters[0] - previous[0]);
                    tx += Math.max(0, counters[1] - previous[1]);
                }
            }
            const seconds = Math.max(0.001, (nowMs - internal.prevNetworkSampleMs) / 1000);
            internal.networkDown = root._formatBytes(rx / seconds);
            internal.networkUp = root._formatBytes(tx / seconds);
        }
        internal.previousInterfaces = interfaces;
        internal.prevNetworkSampleMs = nowMs;
    }

    function _applyUptimeSnapshot(parts) {
        if (parts.length < 2)
            return;

        const totalSeconds = parseInt(parts[1]);
        if (isNaN(totalSeconds))
            return;

        const days = Math.floor(totalSeconds / 86400);
        const hours = Math.floor((totalSeconds % 86400) / 3600);
        const minutes = Math.floor((totalSeconds % 3600) / 60);

        if (days > 0) {
            internal.uptime = days + "d " + hours + "h";
        } else if (hours > 0) {
            internal.uptime = hours + "h " + minutes + "m";
        } else {
            internal.uptime = minutes + "m";
        }
    }

    function _readCpuStats() {
        cpuFile.reload();
        if (cpuTempPath !== "")
            cpuTempFile.reload();
    }

    function _readCoreStats() {
        memFile.reload();
        loadAvgFile.reload();
        networkFile.reload();
    }

    ElapsedTimer { id: networkClock }

    FileView {
        preload: root.active
        printErrors: false
        id: cpuFile
        path: "/proc/stat"
        onLoaded: {
            if (!root.active)
                return;
            root._applyProcStat(text());
        }
    }

    FileView {
        preload: root.active
        printErrors: false
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            if (!root.active)
                return;
            const data = text();
            const total = /^MemTotal:\s+(\d+)/m.exec(data);
            const available = /^MemAvailable:\s+(\d+)/m.exec(data);
            if (total && available)
                root._applyRamSnapshot(["ram", Number(total[1]) * 1024, (Number(total[1]) - Number(available[1])) * 1024]);

            const swapTotal = /^SwapTotal:\s+(\d+)/m.exec(data);
            const swapFree = /^SwapFree:\s+(\d+)/m.exec(data);
            if (swapTotal && swapFree) {
                const swapTotalKb = Number(swapTotal[1]);
                const swapFreeKb = Number(swapFree[1]);
                root._applySwapSnapshot(swapTotalKb * 1024, Math.max(0, swapTotalKb - swapFreeKb) * 1024);
            } else {
                root._applySwapSnapshot(0, 0);
            }
        }
    }

    FileView {
        preload: root.active
        printErrors: false
        id: loadAvgFile
        path: "/proc/loadavg"
        onLoaded: {
            if (!root.active)
                return;
            const parts = text().trim().split(/\s+/);
            if (parts.length >= 3)
                internal.loadAverage = parts[0] + " · " + parts[1] + " · " + parts[2];
        }
    }

    FileView {
        preload: root.active
        printErrors: false
        id: uptimeFile
        path: "/proc/uptime"
        onLoaded: {
            if (!root.active)
                return;
            root._applyUptimeSnapshot(["uptime", text().trim().split(/\s+/)[0]]);
        }
    }

    // /proc/net/dev exposes the same counters as sysfs and includes hotplugged
    // interfaces automatically, without discovery or one reader per interface.
    FileView {
        preload: root.active
        printErrors: false
        id: networkFile
        path: "/proc/net/dev"
        onLoaded: {
            if (!root.active)
                return;
            const interfaces = new Map();
            for (const line of text().split("\n")) {
                const colon = line.indexOf(":");
                if (colon < 0)
                    continue;
                const name = line.slice(0, colon).trim();
                const counters = line.slice(colon + 1).trim().split(/\s+/);
                if (name !== "lo" && counters.length >= 9)
                    interfaces.set(name, [Number(counters[0]), Number(counters[8])]);
            }
            root._applyNetworkSnapshot(interfaces);
        }
    }

    FileView {
        preload: root.active && root.cpuTempPath !== ""
        printErrors: false
        id: cpuTempFile
        path: root.cpuTempPath
        onLoaded: {
            const value = parseInt(text());
            if (root.active && !isNaN(value))
                internal.cpuTemp = Math.round(value / 1000);
        }
    }

    FileView {
        preload: root.active && root.gpuMonitorEnabled && root.gpuUsagePath !== ""
        printErrors: false
        id: gpuUsageFile
        path: root.gpuUsagePath
        onLoaded: {
            const value = parseInt(text());
            if (root.active && root.gpuMonitorEnabled) {
                internal.gpuUsageKnown = !isNaN(value);
                if (internal.gpuUsageKnown)
                    internal.gpuUsage = value;
            }
        }
    }

    FileView {
        preload: root.active && root.gpuMonitorEnabled && root.gpuTempPath !== ""
        printErrors: false
        id: gpuTempFile
        path: root.gpuTempPath
        onLoaded: {
            const value = parseInt(text());
            if (root.active && root.gpuMonitorEnabled) {
                internal.gpuTempKnown = !isNaN(value);
                if (internal.gpuTempKnown)
                    internal.gpuTemp = Math.round(value / 1000);
            }
        }
    }

    // ========================================================================
    // DISK MONITORING
    // ========================================================================

    Process {
        id: updateDisk
        command: ["df", "-B1", "/"]
        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split(/\s+/);
                if (parts.length >= 6) {
                    const total = parseFloat(parts[1]);
                    const used = parseFloat(parts[2]);
                    if (total > 0) {
                        internal.diskUsage = Math.round((used / total) * 100);
                        internal.diskUsed = root._formatGiB(used);
                        internal.diskTotal = root._formatGiB(total);
                    }
                }
            }
        }
    }

    // ========================================================================
    // TOP PROCESSES MONITORING (LIVE INTERVAL %CPU VIA /proc/[pid]/stat)
    // ========================================================================

    Process {
        id: updateProcs
        command: [
            "sh",
            "-c",
            "read -r up _ < /proc/uptime; " +
            "printf 'META\\t%s\\n' \"$up\"; " +
            "awk -v pg=" + internal.procPageSize + " 'FNR==1 { line=$0; l=index(line,\"(\"); r=0; " +
            "for(i=length(line);i>0;i--) if(substr(line,i,1)==\")\"){r=i;break} " +
            "if(l>1 && r>l){ pid=substr(line,1,l-2); comm=substr(line,l+1,r-l-1); " +
            "split(substr(line,r+2),f,\" \"); ticks=f[12]+f[13]; rssKb=int((f[22]*pg)/1024); " +
            "if(rssKb>0) printf \"%s\\t%s\\t%d\\t%d\\n\", pid, comm, ticks, rssKb } }' /proc/[0-9]*/stat 2>/dev/null"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.active || !root.procsActive)
                    return;
                const lines = text.split("\n");
                for (let i = 0; i < lines.length; ++i) {
                    const line = lines[i];
                    if (!line)
                        continue;
                    const parts = line.split("\t");
                    if (parts[0] === "META") {
                        internal.currentProcUptimeSec = parseFloat(parts[1]) || 0;
                        continue;
                    }
                    if (parts.length < 4)
                        continue;
                    internal.procBuffer.push({
                        pid: parts[0],
                        name: parts[1].trim(),
                        ticks: parseInt(parts[2], 10) || 0,
                        rssKb: parseInt(parts[3], 10) || 0
                    });
                }
            }
        }
        onExited: {
            if (!root.active || !root.procsActive)
                return;
            const nowSec = internal.currentProcUptimeSec;
            const dtSec = (internal.prevProcUptimeSec > 0 && nowSec > internal.prevProcUptimeSec)
                ? (nowSec - internal.prevProcUptimeSec)
                : 0;
            const clk = internal.procClkTck > 0 ? internal.procClkTck : 100;
            const totalRamKb = (parseFloat(internal.ramTotal) || 0) * 1048576;

            const nextTicks = ({});
            const computed = [];
            const hadPrev = dtSec > 0.05;

            for (let i = 0; i < internal.procBuffer.length; i++) {
                const p = internal.procBuffer[i];
                nextTicks[p.pid] = p.ticks;

                let cpuPct = 0;
                if (hadPrev && internal.prevProcTicks[p.pid] !== undefined) {
                    const deltaTicks = Math.max(0, p.ticks - internal.prevProcTicks[p.pid]);
                    cpuPct = Math.round(((deltaTicks / (dtSec * clk)) * 100) * 10) / 10;
                }

                const memPct = totalRamKb > 0
                    ? Math.round(((p.rssKb / totalRamKb) * 100) * 10) / 10
                    : 0;

                computed.push({
                    pid: p.pid,
                    name: p.name,
                    cpu: cpuPct,
                    mem: memPct,
                    memLabel: root._formatRssKb(p.rssKb),
                    rssKb: p.rssKb
                });
            }

            internal.prevProcTicks = nextTicks;
            internal.prevProcUptimeSec = nowSec;
            internal.lastComputedProcs = computed;
            root._applyProcessSort();
        }
    }

    // ========================================================================
    // NVIDIA GPU MONITORING
    // ========================================================================

    Process {
        id: updateNvidiaGpu
        running: root.active && root.gpuMonitorEnabled && internal.gpuType === "nvidia" && internal.nvidiaId !== ""
        command: ["nvidia-smi", "--id=" + internal.nvidiaId,
            "--query-gpu=utilization.gpu,temperature.gpu", "--format=csv,noheader,nounits", "-l", "4"]
        stdout: SplitParser {
            onRead: line => {
                if (!root.active || !root.gpuMonitorEnabled)
                    return;
                const parts = line.trim().split(",");
                const usage = parseInt(parts[0]);
                const temp = parseInt(parts[1]);
                internal.gpuUsageKnown = !isNaN(usage);
                internal.gpuTempKnown = !isNaN(temp);
                if (internal.gpuUsageKnown)
                    internal.gpuUsage = usage;
                if (internal.gpuTempKnown)
                    internal.gpuTemp = temp;
            }
        }
    }
}
