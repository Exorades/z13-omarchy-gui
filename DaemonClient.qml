import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
  readonly property string socketPath: runtimeDir + "/z13ctl/z13ctl.sock"
  property var _queue: []
  property var _current: null
  property bool subscriptionWanted: true
  property bool subscriptionReady: false
  readonly property bool busy: _current !== null || _queue.length > 0

  signal response(string tag, var payload)
  signal requestFailed(string tag, string message)
  signal eventReceived(string eventName)
  signal subscriptionChanged(bool connected)

  function request(tag, payload) {
    _queue = _queue.concat([{ tag: String(tag), payload: payload || {} }])
    _pump()
  }

  function _pump() {
    if (_current !== null || _queue.length === 0 || commandSocket.connected) return
    _current = _queue[0]
    _queue = _queue.slice(1)
    commandTimeout.restart()
    commandSocket.connected = true
  }

  function _finish(payload) {
    if (_current === null) return
    var tag = _current.tag
    _current = null
    commandTimeout.stop()
    commandSocket.connected = false
    response(tag, payload)
    Qt.callLater(_pump)
  }

  function _fail(message) {
    if (_current === null) return
    var tag = _current.tag
    _current = null
    commandTimeout.stop()
    commandSocket.connected = false
    requestFailed(tag, String(message || "z13ctl daemon request failed"))
    Qt.callLater(_pump)
  }

  function _parse(line) {
    try {
      return JSON.parse(String(line || ""))
    } catch (_) {
      return null
    }
  }

  function reconnectSubscription() {
    if (!subscriptionWanted || subscriptionSocket.connected) return
    subscriptionReady = false
    subscriptionSocket.connected = true
  }

  Socket {
    id: commandSocket
    path: root.socketPath
    connected: false
    parser: SplitParser {
      onRead: function(line) {
        var payload = root._parse(line)
        if (payload === null) root._fail("Invalid response from z13ctl daemon")
        else root._finish(payload)
      }
    }
    onConnectedChanged: {
      if (connected && root._current !== null) {
        write(JSON.stringify(root._current.payload) + "\n")
        flush()
      } else if (!connected && root._current === null) {
        Qt.callLater(root._pump)
      }
    }
    onError: function(error) { root._fail("z13ctl socket error: " + String(error)) }
  }

  Timer {
    id: commandTimeout
    interval: 12000
    repeat: false
    onTriggered: root._fail("z13ctl daemon request timed out")
  }

  Socket {
    id: subscriptionSocket
    path: root.socketPath
    connected: false
    parser: SplitParser {
      onRead: function(line) {
        var payload = root._parse(line)
        if (payload === null) return
        if (!root.subscriptionReady) {
          root.subscriptionReady = payload.ok === true
          root.subscriptionChanged(root.subscriptionReady)
          if (!root.subscriptionReady) {
            subscriptionSocket.connected = false
            reconnectTimer.restart()
          }
          return
        }
        if (payload.event) root.eventReceived(String(payload.event))
      }
    }
    onConnectedChanged: {
      if (connected) {
        root.subscriptionReady = false
        write(JSON.stringify({
          cmd: "subscribe",
          events: ["gui-toggle", "power-source", "state-changed"]
        }) + "\n")
        flush()
      } else {
        if (root.subscriptionReady) root.subscriptionChanged(false)
        root.subscriptionReady = false
        if (root.subscriptionWanted) reconnectTimer.restart()
      }
    }
    onError: function(_) {
      connected = false
      if (root.subscriptionWanted) reconnectTimer.restart()
    }
  }

  Timer {
    id: reconnectTimer
    interval: 5000
    repeat: false
    onTriggered: root.reconnectSubscription()
  }

  Component.onCompleted: {
    reconnectSubscription()
  }
}
