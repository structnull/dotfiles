pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property var mainBattery: UPower.displayDevice
    readonly property var physicalBattery: {
        const devs = UPower.devices?.values ?? [];
        for (let i = 0; i < devs.length; ++i) {
            if (devs[i] && devs[i].isLaptopBattery && devs[i].nativePath)
                return devs[i];
        }
        return null;
    }
    readonly property string batteryNativePath: physicalBattery?.nativePath ?? ""
    readonly property string sysfsDir: batteryNativePath !== "" ? ("/sys/class/power_supply/" + batteryNativePath) : ""
    readonly property string upowerObjectPath: batteryNativePath !== ""
        ? ("/org/freedesktop/UPower/devices/battery_" + batteryNativePath)
        : ""
    readonly property bool hasBattery: (mainBattery && mainBattery.ready && mainBattery.isLaptopBattery && (mainBattery.isPresent ?? true)) === true
    readonly property int historyWindowMinutes: Math.max(1, Math.round((internal.maxHistoryPoints * internal.sampleIntervalMs) / 60000))

    // Percentage (0 to 100)
    readonly property int percentage: hasBattery ? Math.round(Math.max(0, Math.min(100, mainBattery.percentage * 100))) : 0

    // State (Charging, Discharging, Full...)
    readonly property int state: mainBattery ? mainBattery.state : UPowerDeviceState.Unknown

    readonly property bool isCharging: state === UPowerDeviceState.Charging || state === UPowerDeviceState.PendingCharge
    readonly property bool isDischarging: state === UPowerDeviceState.Discharging || state === UPowerDeviceState.PendingDischarge
    readonly property bool isFull: state === UPowerDeviceState.FullyCharged
    readonly property bool isPlugged: UPower.onBattery === false
    readonly property bool isLow: hasBattery && percentage < 20 && !isCharging

    // UPower reports battery flow. It cannot measure total AC or system draw.
    readonly property real powerRateW: hasBattery ? Math.abs(mainBattery.changeRate) : 0
    readonly property bool powerRateKnown: hasBattery && powerRateW > 0.05
    readonly property string powerRateLabel: isCharging ? "Charging" : (isDischarging ? "Power draw" : "Power")
    readonly property string powerRateSource: powerRateKnown ? "UPower energy-rate" : "No battery flow reported"
    readonly property int timeToFullSeconds: hasBattery ? Math.round(mainBattery.timeToFull) : 0
    readonly property int timeToEmptySeconds: hasBattery ? Math.round(mainBattery.timeToEmpty) : 0
    readonly property var powerHistory: internal.powerHistory
    readonly property var percentageHistory: internal.percentageHistory
    readonly property real maxObservedPowerW: internal.maxObservedPowerW

    // Extended battery telemetry (native UPowerDevice properties where available,
    // with on-demand upower/gdbus fallback only for fields UPowerDevice omits)
    readonly property real energyNowWh: hasBattery && mainBattery.energy > 0 ? mainBattery.energy : internal.energyNowWh
    readonly property real energyFullWh: hasBattery && mainBattery.energyCapacity > 0 ? mainBattery.energyCapacity : internal.energyFullWh
    readonly property real energyFullDesignWh: internal.energyFullDesignWh
    readonly property int healthPercent: hasBattery && mainBattery.healthSupported && mainBattery.healthPercentage > 0
        ? Math.round(mainBattery.healthPercentage)
        : internal.healthPercent
    readonly property real voltageV: internal.voltageV
    readonly property int cycleCount: internal.cycleCount
    readonly property int chargeStartThreshold: internal.chargeStartThreshold
    readonly property int chargeEndThreshold: internal.chargeEndThreshold
    readonly property bool chargeThresholdSupported: internal.chargeThresholdSupported
    readonly property bool isChargeLimited: hasBattery && isPlugged && !isCharging && !isDischarging
        && chargeThresholdSupported && chargeEndThreshold > 0 && chargeEndThreshold < 100
        && percentage >= chargeEndThreshold - 2

    // 24-hour history buckets (array of 24 objects, oldest -> current hour)
    readonly property var hourlyHistory: internal.hourlyHistory
    readonly property int screenOn24hSeconds: internal.screenOn24hSeconds
    readonly property int used24hPercent: internal.used24hPercent
    readonly property bool hasHourlyHistory: internal.hasHourlyHistory

    readonly property string statusText: {
        if (!hasBattery)
            return isPlugged ? "AC Power" : "No battery";
        if (isCharging)
            return "Charging";
        if (isChargeLimited)
            return "Charge limited";
        if (isFull)
            return "Fully charged";
        if (isPlugged)
            return "Plugged in";
        if (isDischarging)
            return "Discharging";
        return UPowerDeviceState.toString(state);
    }

    function formatDuration(totalSeconds) {
        const sec = Math.max(0, Math.round(totalSeconds));
        if (sec <= 0)
            return "—";
        const hours = Math.floor(sec / 3600);
        const minutes = Math.floor((sec % 3600) / 60);
        if (hours > 0)
            return hours + "h " + minutes + "m";
        return Math.max(1, minutes) + "m";
    }

    function cyclePowerProfile() {
        const current = PowerProfiles.profile;
        if (current === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (current === PowerProfile.Balanced) {
            PowerProfiles.profile = PowerProfiles.hasPerformanceProfile
                ? PowerProfile.Performance
                : PowerProfile.PowerSaver;
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }

    property int detailConsumers: 0
    readonly property bool detailsActive: detailConsumers > 0

    function acquireDetails() {
        detailConsumers++;
        if (detailConsumers === 1 && hasBattery) {
            captureHistorySample();
            refreshDetails();
        }
    }

    function releaseDetails() {
        detailConsumers = Math.max(0, detailConsumers - 1);
    }

    function refreshDetails() {
        if (!hasBattery)
            return;
        if (sysfsDir !== "") {
            sysfsUeventFile.reload();
            sysfsEndThreshFile.reload();
            sysfsStartThreshFile.reload();
        }
        if (upowerObjectPath !== "" && !historyProc.running) {
            historyProc.command = [
                "gdbus", "call", "--system",
                "--dest", "org.freedesktop.UPower",
                "--object-path", upowerObjectPath,
                "--method", "org.freedesktop.UPower.Device.GetHistory",
                "charge", "86400", "1000"
            ];
            historyProc.running = true;
        }
    }

    function _parseSysfsUevent(raw: string) {
        if (!raw)
            return;
        const kv = {};
        const lines = raw.split("\n");
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i];
            const eq = line.indexOf("=");
            if (eq > 0)
                kv[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
        }

        const vNowUv = parseFloat(kv["POWER_SUPPLY_VOLTAGE_NOW"]);
        const vMinUv = parseFloat(kv["POWER_SUPPLY_VOLTAGE_MIN_DESIGN"]);
        if (Number.isFinite(vNowUv) && vNowUv > 0)
            internal.voltageV = vNowUv / 1e6;

        const designV = (Number.isFinite(vMinUv) && vMinUv > 0)
            ? (vMinUv / 1e6)
            : ((Number.isFinite(vNowUv) && vNowUv > 0) ? (vNowUv / 1e6) : 0);

        const eDesignUwh = parseFloat(kv["POWER_SUPPLY_ENERGY_FULL_DESIGN"]);
        const eFullUwh = parseFloat(kv["POWER_SUPPLY_ENERGY_FULL"]);
        const eNowUwh = parseFloat(kv["POWER_SUPPLY_ENERGY_NOW"]);

        if (Number.isFinite(eDesignUwh) && eDesignUwh > 0) {
            internal.energyFullDesignWh = eDesignUwh / 1e6;
        } else {
            const cDesignUah = parseFloat(kv["POWER_SUPPLY_CHARGE_FULL_DESIGN"]);
            if (Number.isFinite(cDesignUah) && cDesignUah > 0 && designV > 0)
                internal.energyFullDesignWh = (cDesignUah / 1e6) * designV;
        }

        if (Number.isFinite(eFullUwh) && eFullUwh > 0) {
            internal.energyFullWh = eFullUwh / 1e6;
        } else {
            const cFullUah = parseFloat(kv["POWER_SUPPLY_CHARGE_FULL"]);
            if (Number.isFinite(cFullUah) && cFullUah > 0 && designV > 0)
                internal.energyFullWh = (cFullUah / 1e6) * designV;
        }

        if (Number.isFinite(eNowUwh) && eNowUwh > 0) {
            internal.energyNowWh = eNowUwh / 1e6;
        } else {
            const cNowUah = parseFloat(kv["POWER_SUPPLY_CHARGE_NOW"]);
            if (Number.isFinite(cNowUah) && cNowUah > 0 && designV > 0)
                internal.energyNowWh = (cNowUah / 1e6) * designV;
        }

        const cycles = parseInt(kv["POWER_SUPPLY_CYCLE_COUNT"], 10);
        if (Number.isFinite(cycles) && cycles >= 0)
            internal.cycleCount = cycles;

        if (internal.healthPercent <= 0 && root.energyFullWh > 0 && internal.energyFullDesignWh > 0)
            internal.healthPercent = Math.round((root.energyFullWh / internal.energyFullDesignWh) * 100);

        root.detailsChanged();
    }

    function _parseHistoryOutput(raw: string) {
        const pts = [];
        const re = /\((?:uint32\s+)?(\d+),\s*([\d.]+),\s*(?:uint32\s+)?(\d+)\)/g;
        let match;
        while ((match = re.exec(raw)) !== null) {
            pts.push({
                ts: parseInt(match[1], 10),
                pct: parseFloat(match[2]),
                state: parseInt(match[3], 10)
            });
        }
        root._buildHourlyBuckets(pts);
        root.detailsChanged();
    }

    // Icon logic here.
    function getBatteryIcon() {
        if (!hasBattery)
            return isPlugged ? "" : "󱉝";
        if (isCharging)
            return "󰂄";
        if (isPlugged && !isDischarging)
            return "󰂄";

        const p = percentage;
        if (p >= 90)
            return "󰁹";
        if (p >= 60)
            return "󰂀";
        if (p >= 40)
            return "󰁾";
        if (p >= 10)
            return "󰁼";
        return "󰁺";
    }

    function _pushHistoryValue(values, nextValue) {
        const updated = values.slice(0);
        updated.push(nextValue);
        while (updated.length > internal.maxHistoryPoints)
            updated.shift();
        return updated;
    }

    function captureHistorySample() {
        const nextPowerHistory = _pushHistoryValue(internal.powerHistory, powerRateW);
        const nextPercentageHistory = _pushHistoryValue(internal.percentageHistory, percentage);
        internal.powerHistory = nextPowerHistory;
        internal.percentageHistory = nextPercentageHistory;
        internal.maxObservedPowerW = Math.max(20, Math.max.apply(Math, nextPowerHistory));
        internal.updateCurrentHourBucket();
        historyChanged();
    }

    function _currentUpowerStateCode() {
        if (isCharging)
            return 1;
        if (isDischarging)
            return 2;
        if (isFull || isPlugged)
            return 4;
        return 0;
    }

    function _formatHourLabel(dateObj) {
        const h = dateObj.getHours();
        return (h < 10 ? "0" : "") + h + ":00";
    }

    function _buildHourlyBuckets(rawPoints) {
        const nowMs = Date.now();
        const nowSec = Math.floor(nowMs / 1000);
        const windowStart = nowSec - 86400;

        const curHourDate = new Date(nowMs);
        curHourDate.setMinutes(0, 0, 0);
        const currentHourStart = Math.floor(curHourDate.getTime() / 1000);

        const points = rawPoints.slice(0);
        points.sort((a, b) => a.ts - b.ts);
        // Append live reading as the freshest sample
        points.push({
            ts: nowSec,
            pct: root.percentage,
            state: root._currentUpowerStateCode()
        });

        const firstBucketStart = currentHourStart - 23 * 3600;

        // Per-bucket accumulators filled in a single O(N) pass
        const activeTime = new Array(24).fill(0);
        const chargingTime = new Array(24).fill(0);
        const dischargingTime = new Array(24).fill(0);
        const pctSum = new Array(24).fill(0);
        const pctCount = new Array(24).fill(0);
        const lastKnownPct = new Array(24).fill(-1);
        const lastKnownState = new Array(24).fill(0);
        let prePct = -1;
        let preState = 0;

        for (let p = 0; p < points.length; ++p) {
            const pt = points[p];
            if (pt.state === 0 || pt.pct <= 0)
                continue;
            if (pt.ts < firstBucketStart) {
                prePct = pt.pct;
                preState = pt.state;
            } else if (pt.ts <= nowSec) {
                const idx = Math.min(23, Math.floor((pt.ts - firstBucketStart) / 3600));
                pctSum[idx] += pt.pct;
                pctCount[idx]++;
                lastKnownPct[idx] = pt.pct;
                lastKnownState[idx] = pt.state;
                if (idx > 0 && pt.ts === firstBucketStart + idx * 3600) {
                    pctSum[idx - 1] += pt.pct;
                    pctCount[idx - 1]++;
                    lastKnownPct[idx - 1] = pt.pct;
                    lastKnownState[idx - 1] = pt.state;
                }
            }
        }

        // Compute 24h discharge usage, awake duration, and per-bucket awake/state spans in O(N + 24)
        let usedPct = 0;
        let awakeSec = 0;

        for (let i = 1; i < points.length; ++i) {
            const prev = points[i - 1];
            const cur = points[i];

            // Both endpoints have valid non-unknown state -> system was awake across the span
            if (prev.state !== 0 && cur.state !== 0) {
                if (cur.ts > windowStart) {
                    const segStart = Math.max(prev.ts, windowStart);
                    const segEnd = Math.min(cur.ts, nowSec);
                    if (segEnd > segStart) {
                        awakeSec += (segEnd - segStart);
                        if (cur.pct < prev.pct && prev.pct > 0) {
                            const drop = prev.pct - cur.pct;
                            // Ignore tiny 1% float wobble while plugged & full
                            if (cur.state === 2 || prev.state === 2 || drop >= 2)
                                usedPct += drop;
                        }
                    }
                }

                const ovS = Math.max(prev.ts, firstBucketStart);
                const ovE = Math.min(cur.ts, nowSec);
                if (ovE > ovS) {
                    const startIdx = Math.max(0, Math.min(23, Math.floor((ovS - firstBucketStart) / 3600)));
                    const endIdx = Math.max(0, Math.min(23, Math.floor((ovE - 1 - firstBucketStart) / 3600)));
                    const isChargeState = cur.state === 1 || cur.state === 4 || cur.state === 5;
                    const isDischargeState = cur.state === 2 || cur.state === 6;
                    for (let k = startIdx; k <= endIdx; ++k) {
                        const bStart = firstBucketStart + k * 3600;
                        const bEnd = (k === 23) ? nowSec : (bStart + 3600);
                        const dur = Math.min(ovE, bEnd) - Math.max(ovS, bStart);
                        if (dur <= 0)
                            continue;
                        activeTime[k] += dur;
                        if (isChargeState)
                            chargingTime[k] += dur;
                        else if (isDischargeState)
                            dischargingTime[k] += dur;
                    }
                }
            }
        }

        // Build 24 hourly buckets aligned to local clock hours
        const buckets = [];
        let anyData = false;
        let carryPct = prePct;
        let carryState = preState;

        for (let i = 0; i < 24; ++i) {
            const bStart = firstBucketStart + i * 3600;
            const bDate = new Date(bStart * 1000);

            if (lastKnownPct[i] >= 0) {
                carryPct = lastKnownPct[i];
                carryState = lastKnownState[i];
            }

            let pct = pctCount[i] > 0 ? Math.round(pctSum[i] / pctCount[i]) : Math.round(carryPct);
            const hasData = pct >= 0;
            if (hasData)
                anyData = true;
            else
                pct = 0;

            const isActive = activeTime[i] >= 120 || i === 23;
            let bucketState = "idle";
            if (!hasData)
                bucketState = "empty";
            else if (i === 23)
                bucketState = root.isCharging ? "charging" : (root.isDischarging ? "discharging" : "plugged");
            else if (isActive) {
                if (dischargingTime[i] > chargingTime[i])
                    bucketState = "discharging";
                else if (chargingTime[i] > 0)
                    bucketState = (carryState === 1 || carryState === 5) ? "charging" : "plugged";
                else
                    bucketState = "plugged";
            }

            buckets.push({
                hour: bDate.getHours(),
                label: root._formatHourLabel(bDate),
                percentage: Math.max(0, Math.min(100, pct)),
                active: hasData && isActive,
                charging: bucketState === "charging" || bucketState === "plugged",
                state: bucketState,
                hasData: hasData
            });
        }

        internal.hourlyHistory = buckets;
        internal.hasHourlyHistory = anyData;
        internal.used24hPercent = Math.round(usedPct);
        internal.screenOn24hSeconds = Math.min(86400, Math.round(awakeSec));
    }

    QtObject {
        id: internal

        property int sampleIntervalMs: 5000
        property int maxHistoryPoints: 48
        property real maxObservedPowerW: 20
        property var powerHistory: []
        property var percentageHistory: []

        property real energyNowWh: 0
        property real energyFullWh: 0
        property real energyFullDesignWh: 0
        property int healthPercent: 0
        property real voltageV: 0
        property int cycleCount: -1
        property int chargeStartThreshold: 0
        property int chargeEndThreshold: 0
        property bool chargeThresholdSupported: false

        property var hourlyHistory: []
        property int screenOn24hSeconds: 0
        property int used24hPercent: 0
        property bool hasHourlyHistory: false

        property var parsedPoints: []

        function resetParseBuffer() {
            parsedPoints = [];
        }

        function updateCurrentHourBucket() {
            if (!hourlyHistory || hourlyHistory.length !== 24)
                return;
            const last = hourlyHistory[23];
            const nextState = root.isCharging ? "charging" : (root.isDischarging ? "discharging" : "plugged");
            const nextCharging = root.isCharging || root.isPlugged;
            if (last.percentage === root.percentage && last.state === nextState && last.charging === nextCharging && last.active && last.hasData)
                return;
            const copy = hourlyHistory.slice(0);
            copy[23] = {
                hour: last.hour,
                label: last.label,
                percentage: root.percentage,
                active: true,
                charging: nextCharging,
                state: nextState,
                hasData: true
            };
            hourlyHistory = copy;
        }
    }

    // In-process sysfs telemetry readers (zero upower/sh/awk subprocesses)
    FileView {
        id: sysfsUeventFile
        path: root.sysfsDir !== "" ? (root.sysfsDir + "/uevent") : ""
        preload: root.detailsActive && root.sysfsDir !== ""
        printErrors: false
        onLoaded: root._parseSysfsUevent(text())
    }

    FileView {
        id: sysfsEndThreshFile
        path: root.sysfsDir !== "" ? (root.sysfsDir + "/charge_control_end_threshold") : ""
        preload: root.detailsActive && root.sysfsDir !== ""
        printErrors: false
        onLoaded: {
            const n = parseInt(text().trim(), 10);
            if (Number.isFinite(n) && n > 0) {
                internal.chargeEndThreshold = n;
                internal.chargeThresholdSupported = true;
                root.detailsChanged();
            }
        }
    }

    FileView {
        id: sysfsStartThreshFile
        path: root.sysfsDir !== "" ? (root.sysfsDir + "/charge_control_start_threshold") : ""
        preload: root.detailsActive && root.sysfsDir !== ""
        printErrors: false
        onLoaded: {
            const n = parseInt(text().trim(), 10);
            if (Number.isFinite(n) && n >= 0) {
                internal.chargeStartThreshold = n;
                root.detailsChanged();
            }
        }
    }

    // Direct D-Bus GetHistory query (no sh/upower/grep/awk pipeline)
    Process {
        id: historyProc
        stdout: StdioCollector {
            onStreamFinished: root._parseHistoryOutput(text)
        }
    }

    Timer {
        id: sampleTimer
        interval: internal.sampleIntervalMs
        running: root.hasBattery && root.detailsActive
        repeat: true
        onTriggered: {
            root.captureHistorySample();
        }
    }

    Timer {
        id: detailsTimer
        interval: 300000
        running: root.hasBattery && root.detailsActive
        repeat: true
        onTriggered: root.refreshDetails()
    }

    // Defer extended sysfs/history queries until BatteryStatusWindow opens.
    onHasBatteryChanged: {
        if (hasBattery && detailsActive)
            refreshDetails();
    }
    onBatteryNativePathChanged: {
        if (hasBattery && detailsActive && batteryNativePath !== "")
            refreshDetails();
    }

    signal historyChanged
    signal detailsChanged
}
