pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property string socketPath: Hyprland.requestSocketPath || ""
    readonly property bool available: socketPath !== ""

    property var _queue: []
    property var _active: null
    property string _buffer: ""
    property bool _sent: false

    function request(payload: string, callback) {
        if (!available || !payload) {
            if (typeof callback === "function")
                callback(false, "");
            return;
        }
        _queue.push({ payload: payload, callback: callback || null });
        if (!_active)
            _pump();
    }

    function _pump() {
        if (_active || _queue.length === 0)
            return;
        _active = _queue.shift();
        _buffer = "";
        _sent = false;
        timeoutTimer.restart();
        sock.connected = true;
    }

    function _finish(ok: bool) {
        timeoutTimer.stop();
        const done = _active;
        const response = _buffer;
        _active = null;
        _buffer = "";
        _sent = false;
        if (sock.connected)
            sock.connected = false;
        if (done && typeof done.callback === "function") {
            try {
                done.callback(ok, response);
            } catch (e) {
                console.warn("[HyprlandIpc] callback error:", e);
            }
        }
        if (_queue.length > 0)
            Qt.callLater(root._pump);
    }

    Timer {
        id: timeoutTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (root._active)
                root._finish(false);
        }
    }

    Socket {
        id: sock
        path: root.socketPath
        connected: false

        onConnectedChanged: {
            if (connected) {
                if (!root._active) {
                    connected = false;
                    return;
                }
                root._sent = true;
                write(root._active.payload);
                flush();
            } else if (root._active && root._sent) {
                // Hyprland closes the one-shot request socket after flushing the reply.
                root._finish(true);
            }
        }

        onError: errorCode => {
            // PeerClosedError (1) is expected EOF after Hyprland writes its response.
            if (root._active && !root._sent)
                root._finish(false);
        }

        parser: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                if (root._active)
                    root._buffer += chunk;
            }
        }
    }
}
