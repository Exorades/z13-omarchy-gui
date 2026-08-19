import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
  readonly property string socketPath: runtimeDir + "/z13ctl/z13ctl.sock"
  property var _queue: []
  property var _current: null
  property var _commandSocket: null
  property var _subscriptionSocket: null
  property bool _closingSubscription: false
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

  function _destroyCommandSocket() {
    var socket = _commandSocket
    _commandSocket = null
    if (!socket) return
    socket.connected = false
    socket.destroy()
  }

  function _pump() {
    if (_current !== null || _queue.length === 0 || _commandSocket !== null) return
    _current = _queue[0]
    _queue = _queue.slice(1)
    _commandSocket = commandSocketComponent.createObject(root, { client: root })
    if (_commandSocket === null) {
      _fail("Could not create the z13ctl socket client")
      return
    }
    commandTimeout.restart()
    _commandSocket.connected = true
  }

  function _finish(payload) {
    if (_current === null) return
    var tag = _current.tag
    _current = null
    commandTimeout.stop()
    _destroyCommandSocket()
    response(tag, payload)
    Qt.callLater(_pump)
  }

  function _fail(message) {
    if (_current === null) return
    var failed = [_current].concat(_queue)
    _current = null
    _queue = []
    commandTimeout.stop()
    _destroyCommandSocket()
    for (var i = 0; i < failed.length; i++)
      requestFailed(failed[i].tag, String(message || "z13ctl daemon request failed"))
  }

  function _parse(line) {
    try {
      return JSON.parse(String(line || ""))
    } catch (_) {
      return null
    }
  }

  function _destroySubscription() {
    var socket = _subscriptionSocket
    _subscriptionSocket = null
    _closingSubscription = true
    if (subscriptionReady) subscriptionChanged(false)
    subscriptionReady = false
    if (socket) {
      socket.connected = false
      socket.destroy()
    }
    _closingSubscription = false
  }

  function reconnectSubscription() {
    if (!subscriptionWanted || _subscriptionSocket !== null) return
    _subscriptionSocket = subscriptionSocketComponent.createObject(root, { client: root })
    if (_subscriptionSocket === null) {
      reconnectTimer.restart()
      return
    }
    _subscriptionSocket.connected = true
  }

  function _subscriptionLine(line) {
    var payload = _parse(line)
    if (payload === null) return
    if (!subscriptionReady) {
      subscriptionReady = payload.ok === true
      subscriptionChanged(subscriptionReady)
      if (!subscriptionReady) _subscriptionFailed()
      return
    }
    if (payload.event) eventReceived(String(payload.event))
  }

  function _subscriptionFailed() {
    if (_closingSubscription) return
    _destroySubscription()
    if (subscriptionWanted) reconnectTimer.restart()
  }

  Component {
    id: commandSocketComponent

    Socket {
      id: connection
      required property var client
      path: client.socketPath
      connected: false
      parser: SplitParser {
        onRead: function(line) {
          var payload = connection.client._parse(line)
          if (payload === null) connection.client._fail("Invalid response from z13ctl daemon")
          else connection.client._finish(payload)
        }
      }
      onConnectedChanged: {
        if (connected && client._current !== null) {
          write(JSON.stringify(client._current.payload) + "\n")
          flush()
        }
      }
      onError: function(_) { client._fail("Cannot connect to the z13ctl daemon") }
    }
  }

  Component {
    id: subscriptionSocketComponent

    Socket {
      id: connection
      required property var client
      path: client.socketPath
      connected: false
      parser: SplitParser {
        onRead: function(line) { connection.client._subscriptionLine(line) }
      }
      onConnectedChanged: {
        if (connected) {
          write(JSON.stringify({
            cmd: "subscribe",
            events: ["gui-toggle", "power-source", "state-changed"]
          }) + "\n")
          flush()
        } else if (!client._closingSubscription) {
          client._subscriptionFailed()
        }
      }
      onError: function(_) { client._subscriptionFailed() }
    }
  }

  Timer {
    id: commandTimeout
    interval: 12000
    repeat: false
    onTriggered: root._fail("z13ctl daemon request timed out")
  }

  Timer {
    id: reconnectTimer
    interval: 5000
    repeat: false
    onTriggered: root.reconnectSubscription()
  }

  Component.onCompleted: reconnectSubscription()
}
