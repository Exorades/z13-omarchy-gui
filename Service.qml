import QtQuick
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  property bool installed: false
  property bool panelOpen: false
  property string version: ""
  property bool daemonAvailable: false
  property bool subscriptionReady: false
  property bool refreshing: false
  property bool refreshAgain: false
  property int pendingQueries: 0
  property string lastError: ""
  property string actionStatus: ""

  property string profile: ""
  property bool onAC: false
  property int temperature: 0
  property int fanRPM: 0
  property int batteryLimit: 0
  property int bootSound: 0
  property int panelOverdrive: 0
  property bool undervoltAvailable: false
  property bool hasKeyboard: false
  property bool hasLightbar: false
  property bool permissionDenied: false

  property var daemonState: ({})
  property var lighting: ({ enabled: false, mode: "static", color: "FF0000", color2: "000000", speed: "normal", brightness: 3 })
  property var deviceLighting: ({})
  property var customProfiles: []
  property var customProfileMap: ({})
  property var autoswitch: ({ enabled: false, ac: "", battery: "", on_ac: false, source_known: false })
  property var fanCurve: ({ mode: 2, points: [] })
  property var tdp: ({ pl1_spl: 0, pl2_sppt: 0, fppt: 0, apu_sppt: 0, platform_sppt: 0 })
  property var undervolt: ({ cpu_co: 0, active: false, profile: "" })
  property var actionQueue: []

  readonly property bool ready: installed && daemonAvailable
  readonly property bool actionBusy: actionProcess.running || actionQueue.length > 0
  readonly property bool busy: actionBusy || refreshing
  readonly property string powerSource: onAC ? "AC" : "Battery"

  signal guiToggleRequested()
  signal actionFinished(bool success, string message)

  function refresh() {
    if (refreshing) {
      refreshAgain = true
      return
    }
    refreshing = true
    pendingQueries = 9
    var commands = [
      "get-state",
      "profile-get",
      "batterylimit-get",
      "bootsound-get",
      "paneloverdrive-get",
      "profile-list",
      "autoswitch-get",
      "fancurve-get",
      "tdp-get",
      "undervolt-get"
    ]
    pendingQueries = commands.length
    for (var i = 0; i < commands.length; i++)
      daemon.request(commands[i], { cmd: commands[i] })
    if (!deviceProcess.running) deviceProcess.running = true
  }

  function finishQuery() {
    pendingQueries = Math.max(0, pendingQueries - 1)
    if (pendingQueries !== 0) return
    refreshing = false
    if (refreshAgain) {
      refreshAgain = false
      Qt.callLater(refresh)
    }
  }

  function parseValue(payload, fallback) {
    return Model.parseJson(payload && payload.value !== undefined ? payload.value : "", fallback)
  }

  function handleResponse(tag, payload) {
    if (!payload || payload.ok !== true) {
      if (tag === "get-state") {
        daemonAvailable = false
        lastError = Model.elide(payload && payload.error ? payload.error : "z13ctl daemon rejected the state request")
      }
      finishQuery()
      return
    }

    daemonAvailable = true
    if (tag === "get-state") {
      var state = payload.state || {}
      daemonState = state
      if (state.lighting) lighting = state.lighting
      if (state.devices) deviceLighting = state.devices
      if (state.custom_profiles) customProfileMap = state.custom_profiles
      if (state.fan_curve) fanCurve = state.fan_curve
      if (state.tdp) tdp = state.tdp
      if (state.undervolt) undervolt = state.undervolt
      if (state.undervolt_available !== undefined) undervoltAvailable = state.undervolt_available === true
      if (state.on_ac !== undefined) onAC = state.on_ac === true
      if (state.temperature !== undefined) temperature = Number(state.temperature) || 0
      if (state.fan_rpm !== undefined) fanRPM = Number(state.fan_rpm) || 0
      lastError = ""
    } else if (tag === "profile-get") {
      profile = String(payload.value || "")
    } else if (tag === "batterylimit-get") {
      batteryLimit = Model.clampInt(payload.value, 40, 100, batteryLimit || 100)
    } else if (tag === "bootsound-get") {
      bootSound = Model.clampInt(payload.value, 0, 1, 0)
    } else if (tag === "paneloverdrive-get") {
      panelOverdrive = Model.clampInt(payload.value, 0, 1, 0)
    } else if (tag === "profile-list") {
      customProfiles = parseValue(payload, [])
    } else if (tag === "autoswitch-get") {
      autoswitch = parseValue(payload, autoswitch)
      if (autoswitch.on_ac !== undefined) onAC = autoswitch.on_ac === true
    } else if (tag === "fancurve-get") {
      fanCurve = parseValue(payload, fanCurve)
    } else if (tag === "tdp-get") {
      tdp = parseValue(payload, tdp)
    } else if (tag === "undervolt-get") {
      undervolt = parseValue(payload, undervolt)
    }
    finishQuery()
  }

  function handleFailure(tag, message) {
    if (tag === "get-state") {
      daemonAvailable = false
      lastError = Model.elide(message)
    }
    finishQuery()
  }

  function launchAction(command) {
    actionStdout.buffer = ""
    actionStderr.buffer = ""
    actionProcess.command = command
    actionProcess.running = true
  }

  function runAction(command, successMessage) {
    if (actionBusy) return false
    actionQueue = []
    pendingSuccessMessage = successMessage || "Applied"
    actionStatus = ""
    launchAction(command)
    return true
  }

  function runActionSequence(commands, successMessage) {
    if (actionBusy || !Array.isArray(commands) || commands.length === 0) return false
    actionQueue = commands.slice(1)
    pendingSuccessMessage = successMessage || "Applied"
    actionStatus = ""
    launchAction(commands[0])
    return true
  }

  function targetArgs(target) {
    var name = String(target || "")
    return name !== "" && name !== profile ? ["--profile", name] : []
  }

  function setProfile(name) {
    return runAction(["z13ctl", "profile", "--set", String(name)], "Profile applied")
  }

  function customProfileExists(name) {
    for (var i = 0; i < customProfiles.length; i++) {
      if (String(customProfiles[i].name || "") === name) return true
    }
    return false
  }

  function presetProfileCommands(name, updateExisting) {
    var config = Model.powerPresetForProfile(name)
    if (!config || config.stock === true) return []

    var exists = customProfileExists(name)
    var commands = []
    if (!exists) commands.push(["z13ctl", "profile", "--create", name])
    if (!exists || updateExisting === true) {
      var tdpCommand = [
        "z13ctl", "tdp", "--set", String(config.pl1),
        "--pl1", String(config.pl1), "--pl2", String(config.pl2), "--pl3", String(config.pl3)
      ]
      if (profile !== name) tdpCommand = tdpCommand.concat(["--profile", name])
      commands.push(tdpCommand)
    }
    return commands
  }

  function applyPowerPreset(preset) {
    var config = Model.powerPreset(preset)
    if (!config) return false
    if (config.stock === true) return setProfile(config.profile)

    var name = String(config.profile)
    var commands = presetProfileCommands(name, true)
    commands.push(["z13ctl", "profile", "--set", name])
    return runActionSequence(commands, Model.profileLabel(name) + " applied")
  }

  function createProfile(name) {
    return runAction(["z13ctl", "profile", "--create", String(name)], "Profile created")
  }

  function saveProfileAs(name) {
    return runAction(["z13ctl", "profile", "--save-as", String(name)], "Profile saved")
  }

  function deleteProfile(name) {
    return runAction(["z13ctl", "profile", "--delete", String(name)], "Profile deleted")
  }

  function configureAutoswitch(enabled, ac, battery) {
    var acTarget = String(ac || "")
    var batteryTarget = String(battery || "")
    if (enabled && acTarget === "" && batteryTarget === "") {
      acTarget = "performance"
      batteryTarget = "eco-15w"
    }

    var commands = []
    if (enabled) {
      commands = commands.concat(presetProfileCommands(acTarget, false))
      commands = commands.concat(presetProfileCommands(batteryTarget, false))
    }
    var command = ["z13ctl", "autoswitch", "--ac", acTarget, "--battery", batteryTarget]
    command.push(enabled ? "--on" : "--off")
    commands.push(command)
    return runActionSequence(commands, enabled ? "Autoswitch enabled" : "Autoswitch disabled")
  }

  function setBatteryLimit(value) {
    return runAction(["z13ctl", "batterylimit", "--set", String(Model.clampInt(value, 40, 100, 80))], "Charge limit applied")
  }

  function setBootSound(enabled) {
    return runAction(["z13ctl", "bootsound", "--set", enabled ? "1" : "0"], "Boot sound updated")
  }

  function setPanelOverdrive(enabled) {
    return runAction(["z13ctl", "paneloverdrive", "--set", enabled ? "1" : "0"], "Panel overdrive updated")
  }

  function setTdp(target, pl1, pl2, pl3, force) {
    var one = Model.clampInt(pl1, 5, 93, 50)
    var two = Model.clampInt(pl2, 5, 93, one)
    var three = Model.clampInt(pl3, 5, 93, two)
    var command = ["z13ctl", "tdp", "--set", String(one), "--pl1", String(one), "--pl2", String(two), "--pl3", String(three)]
    if (force === true) command.push("--force")
    command = command.concat(targetArgs(target))
    return runAction(command, "TDP limits saved")
  }

  function resetTdp(target) {
    return runAction(["z13ctl", "tdp", "--reset"].concat(targetArgs(target)), "TDP limits reset")
  }

  function setFanCurve(target, points) {
    return runAction(["z13ctl", "fancurve", "--set", Model.curveString(points)].concat(targetArgs(target)), "Fan curve saved")
  }

  function resetFanCurve(target) {
    return runAction(["z13ctl", "fancurve", "--reset"].concat(targetArgs(target)), "Fan control reset")
  }

  function setUndervolt(target, offset) {
    var value = Model.clampInt(offset, -40, 0, 0)
    return runAction(["z13ctl", "undervolt", "--set", String(value)].concat(targetArgs(target)), "Undervolt saved")
  }

  function resetUndervolt(target) {
    return runAction(["z13ctl", "undervolt", "--reset"].concat(targetArgs(target)), "Undervolt reset")
  }

  function lightingState(device) {
    var key = String(device || "")
    if (key !== "" && deviceLighting && deviceLighting[key]) return deviceLighting[key]
    return lighting
  }

  function applyLighting(device, mode, color, color2, speed, brightness) {
    var command = [
      "z13ctl", "apply",
      "--mode", Model.normalizeMode(mode),
      "--color", Model.normalizeColor(color, "FF0000"),
      "--color2", Model.normalizeColor(color2, "000000"),
      "--speed", Model.normalizeSpeed(speed),
      "--brightness", ["off", "low", "medium", "high"][Model.clampInt(brightness, 0, 3, 3)]
    ]
    if (String(device || "") !== "") command = command.concat(["--device", String(device)])
    return runAction(command, "Lighting applied")
  }

  function setLightingBrightness(device, brightness) {
    var level = ["off", "low", "medium", "high"][Model.clampInt(brightness, 0, 3, 3)]
    var command = ["z13ctl", "brightness", level]
    if (String(device || "") !== "") command = command.concat(["--device", String(device)])
    return runAction(command, "Brightness applied")
  }

  function turnLightingOff(device) {
    var command = ["z13ctl", "off"]
    if (String(device || "") !== "") command = command.concat(["--device", String(device)])
    return runAction(command, "Lighting off")
  }

  function startDaemon() {
    return runAction(["systemctl", "--user", "start", "z13ctl.socket", "z13ctl.service"], "z13ctl started")
  }

  property string pendingSuccessMessage: "Applied"

  DaemonClient {
    id: daemon
    onResponse: function(tag, payload) { root.handleResponse(tag, payload) }
    onRequestFailed: function(tag, message) { root.handleFailure(tag, message) }
    onEventReceived: function(eventName) {
      if (eventName === "gui-toggle") root.guiToggleRequested()
      else root.refresh()
    }
    onSubscriptionChanged: function(connected) {
      root.subscriptionReady = connected
      if (connected) root.refresh()
    }
  }

  Process {
    id: versionProcess
    command: ["z13ctl", "--version"]
    stdout: StdioCollector { id: versionStdout; waitForEnd: true }
    stderr: StdioCollector { id: versionStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.installed = exitCode === 0
      var match = String(versionStdout.text || "").match(/([0-9]+\.[0-9]+\.[0-9]+)/)
      root.version = match ? match[1] : ""
      if (!root.installed) root.lastError = Model.elide(versionStderr.text || "z13ctl is not installed")
    }
  }

  Process {
    id: deviceProcess
    command: ["z13ctl", "list"]
    stdout: StdioCollector { id: deviceStdout; waitForEnd: true }
    stderr: StdioCollector { id: deviceStderr; waitForEnd: true }
    onExited: function(_) {
      var devices = Model.parseDevices(String(deviceStdout.text || "") + "\n" + String(deviceStderr.text || ""))
      root.hasKeyboard = devices.keyboard
      root.hasLightbar = devices.lightbar
      root.permissionDenied = devices.permissionDenied
    }
  }

  QtObject {
    id: actionStdout
    property string buffer: ""
  }

  QtObject {
    id: actionStderr
    property string buffer: ""
  }

  Process {
    id: actionProcess
    command: []
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: actionStdout.buffer = text }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: actionStderr.buffer = text }
    onExited: function(exitCode) {
      if (exitCode === 0 && root.actionQueue.length > 0) {
        var next = root.actionQueue[0]
        root.actionQueue = root.actionQueue.slice(1)
        Qt.callLater(function() { root.launchAction(next) })
        return
      }

      if (exitCode === 0) {
        root.lastError = ""
        daemon.reconnectSubscription()
        root.actionStatus = root.pendingSuccessMessage
        root.actionFinished(true, root.actionStatus)
      } else {
        root.actionQueue = []
        root.lastError = Model.elide(actionStderr.buffer || actionStdout.buffer || "z13ctl command failed")
        root.actionStatus = root.lastError
        root.actionFinished(false, root.lastError)
      }
      actionStatusTimer.restart()
      refreshDelay.restart()
    }
  }

  Timer {
    id: actionStatusTimer
    interval: 3200
    repeat: false
    onTriggered: root.actionStatus = ""
  }

  Timer {
    id: refreshDelay
    interval: 250
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    interval: root.panelOpen ? 5000 : 30000
    repeat: true
    running: true
    onTriggered: if (!root.refreshing) root.refresh()
  }

  Component.onCompleted: {
    versionProcess.running = true
    deviceProcess.running = true
    refresh()
  }
}
