pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property date date: clock.date

    // Persistent desk timer state (0 idle CPU when not running)
    property int timerDurationSeconds: 1500
    property int timerRemainingSeconds: 1500
    property bool timerRunning: false
    readonly property bool timerActive: timerRunning || (timerRemainingSeconds > 0 && timerRemainingSeconds < timerDurationSeconds)
    readonly property real timerProgress: timerDurationSeconds > 0
        ? Math.max(0, Math.min(1, timerRemainingSeconds / timerDurationSeconds))
        : 0
    readonly property string timerFormatted: {
        const total = Math.max(0, timerRemainingSeconds);
        const hrs = Math.floor(total / 3600);
        const mins = Math.floor((total % 3600) / 60);
        const secs = total % 60;
        const mm = (mins < 10 ? "0" : "") + mins;
        const ss = (secs < 10 ? "0" : "") + secs;
        if (hrs > 0)
            return hrs + ":" + mm + ":" + ss;
        return mm + ":" + ss;
    }

    function format(fmt: string): string {
        return Qt.formatDateTime(clock.date, fmt);
    }

    function setTimerMinutes(mins: int): void {
        const clamped = Math.max(1, Math.min(180, mins));
        timerRunning = false;
        timerDurationSeconds = clamped * 60;
        timerRemainingSeconds = timerDurationSeconds;
    }

    function adjustTimerSeconds(delta: int): void {
        if (timerRunning)
            return;
        const base = timerRemainingSeconds > 0 ? timerRemainingSeconds : timerDurationSeconds;
        const next = Math.max(60, Math.min(10800, base + delta));
        const wasPristine = !timerActive;
        timerRemainingSeconds = next;
        if (wasPristine || next > timerDurationSeconds)
            timerDurationSeconds = next;
    }

    function toggleTimer(): void {
        if (timerRunning) {
            timerRunning = false;
            return;
        }
        if (timerRemainingSeconds <= 0)
            timerRemainingSeconds = timerDurationSeconds;
        if (timerRemainingSeconds > 0)
            timerRunning = true;
    }

    function resetTimer(): void {
        timerRunning = false;
        timerRemainingSeconds = timerDurationSeconds;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: root.timerRunning
        onTriggered: {
            if (root.timerRemainingSeconds > 1) {
                root.timerRemainingSeconds -= 1;
                return;
            }
            root.timerRemainingSeconds = 0;
            root.timerRunning = false;
            timerDoneNotify.running = true;
        }
    }

    Process {
        id: timerDoneNotify
        command: [
            "notify-send",
            "-a",
            "Timer",
            "Timer finished",
            "Your countdown has completed."
        ]
    }

    Process {
        id: resumeMonitor
        property bool awaitingSleepFlag: false
        running: true
        command: [
            "dbus-monitor",
            "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep',path='/org/freedesktop/login1'"
        ]
        stdout: SplitParser {
            onRead: line => {
                const trimmed = line.trim();
                if (trimmed.includes("member=PrepareForSleep")) {
                    resumeMonitor.awaitingSleepFlag = true;
                    return;
                }
                if (!resumeMonitor.awaitingSleepFlag)
                    return;
                resumeMonitor.awaitingSleepFlag = false;
                if (trimmed !== "boolean false")
                    return;

                // Re-enabling reads the wall clock now and reschedules the minute tick.
                clock.enabled = false;
                clock.enabled = true;
            }
        }
    }
}
