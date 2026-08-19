import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Ui
import "../Model.js" as Model

Item {
  id: root

  property var service: null
  property QtObject bar: null
  property color foreground: bar ? bar.foreground : Color.foreground
  property color urgent: bar ? bar.urgent : Color.urgent
  property color dim: Qt.darker(foreground, 1.5)
  property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property string targetDraft: "custom"
  property string profileNameDraft: ""
  property bool advancedTdp: false
  property int tdpBasicDraft: 50
  property int pl1Draft: 50
  property int pl2Draft: 50
  property int pl3Draft: 50
  property var curveDraft: Model.normalizeCurve([])
  property int undervoltDraft: 0
  property bool dirty: false
  property bool confirmHighTdp: false
  property bool confirmTdpReset: false
  property bool confirmDelete: false

  readonly property var customOptions: {
    var source = service && Array.isArray(service.customProfiles) ? service.customProfiles : []
    var result = []
    for (var i = 0; i < source.length; i++) {
      var name = String(source[i].name || "")
      if (name !== "") result.push({ value: name, label: Model.profileLabel(name) })
    }
    if (result.length === 0) result.push({ value: "custom", label: "Custom" })
    return result
  }
  readonly property bool validProfileName: /^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$/.test(profileNameDraft)
  readonly property bool targetIsActive: service && targetDraft === service.profile
  readonly property bool targetIsProtected: targetDraft === "custom" || targetIsActive
  readonly property bool highTdp: pl1Draft > 75
  readonly property bool inputActive: targetDropdown.popupOpen || profileName.activeFocus

  implicitHeight: content.implicitHeight

  function chooseTarget() {
    var found = false
    for (var i = 0; i < customOptions.length; i++) {
      if (customOptions[i].value === targetDraft) found = true
    }
    if (found) return
    if (service && Model.stockProfiles.indexOf(service.profile) < 0) {
      for (var j = 0; j < customOptions.length; j++) {
        if (customOptions[j].value === service.profile) {
          targetDraft = service.profile
          return
        }
      }
    }
    targetDraft = customOptions[0].value
  }

  function profileData() {
    if (!service) return ({})
    if (targetDraft === service.profile) return ({
      tdp: service.tdp,
      fan_curve: service.fanCurve,
      undervolt: service.undervolt
    })
    var map = service.customProfileMap || ({})
    return map[targetDraft] || ({})
  }

  function syncDrafts(force) {
    chooseTarget()
    if (dirty && force !== true) return
    var data = profileData()
    var targetTdp = data.tdp || (service ? service.tdp : null) || ({})
    pl1Draft = Model.clampInt(targetTdp.pl1_spl, 5, 93, 50)
    pl2Draft = Model.clampInt(targetTdp.pl2_sppt, 5, 93, pl1Draft)
    pl3Draft = Model.clampInt(targetTdp.fppt, 5, 93, pl2Draft)
    tdpBasicDraft = Math.min(75, pl1Draft)
    advancedTdp = pl1Draft !== pl2Draft || pl2Draft !== pl3Draft || pl1Draft > 75
    var curve = data.fan_curve || (service ? service.fanCurve : null) || ({})
    curveDraft = Model.normalizeCurve(curve.points || [])
    if (pl1Draft > 75) curveDraft = Model.applyFanFloor(curveDraft)
    var uv = data.undervolt || (service ? service.undervolt : null) || ({})
    undervoltDraft = Model.clampInt(uv.cpu_co, -40, 0, 0)
    confirmHighTdp = false
    confirmTdpReset = false
    confirmDelete = false
    dirty = false
  }

  function applyTdp() {
    if (!service) return
    if (!advancedTdp) {
      service.setTdp(targetDraft, tdpBasicDraft, tdpBasicDraft, tdpBasicDraft, false)
      return
    }
    if (highTdp && !confirmHighTdp) {
      confirmHighTdp = true
      return
    }
    service.setTdp(targetDraft, pl1Draft, pl2Draft, pl3Draft, highTdp)
  }

  Connections {
    target: root.service
    function onCustomProfilesChanged() { root.chooseTarget(); root.syncDrafts(false) }
    function onCustomProfileMapChanged() { root.syncDrafts(false) }
    function onActionFinished(success, _) {
      if (success) {
        root.dirty = false
        resyncTimer.restart()
      }
    }
  }

  Timer {
    id: resyncTimer
    interval: 600
    repeat: false
    onTriggered: root.syncDrafts(true)
  }

  Component.onCompleted: syncDrafts(true)
  onTargetDraftChanged: syncDrafts(true)

  Column {
    id: content
    width: parent.width
    spacing: Style.space(12)

    PanelSectionHeader {
      text: "CUSTOM PROFILE"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Dropdown {
      id: targetDropdown
      width: parent.width
      label: "Edit target"
      value: root.targetDraft
      options: root.customOptions
      foreground: root.foreground
      fontFamily: root.fontFamily
      onChanged: function(next) { root.targetDraft = next }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)

      TextField {
        id: profileName
        width: parent.width * 0.48
        text: root.profileNameDraft
        placeholderText: "profile-name"
        foreground: root.foreground
        onTextChanged: root.profileNameDraft = text.trim()
      }

      Button {
        width: (parent.width - profileName.width - parent.spacing * 2) / 2
        text: "Create"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.validProfileName && root.service && !root.service.actionBusy
        onClicked: root.service.createProfile(root.profileNameDraft)
      }

      Button {
        width: (parent.width - profileName.width - parent.spacing * 2) / 2
        text: "Save as"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.validProfileName && root.service && Model.stockProfiles.indexOf(root.service.profile) < 0 && !root.service.actionBusy
        onClicked: root.service.saveProfileAs(root.profileNameDraft)
      }
    }

    Button {
      width: parent.width
      text: root.confirmDelete ? "Confirm deletion of " + root.targetDraft : "Delete selected profile"
      foreground: root.confirmDelete ? root.urgent : root.foreground
      fontFamily: root.fontFamily
      bordered: true
      enabled: root.service && !root.targetIsProtected && !root.service.actionBusy
      onClicked: {
        if (!root.confirmDelete) root.confirmDelete = true
        else root.service.deleteProfile(root.targetDraft)
      }
    }

    PanelSeparator { foreground: root.foreground }

    Row {
      width: parent.width
      spacing: Style.space(10)

      Column {
        width: parent.width - advancedSwitch.width - parent.spacing
        spacing: Style.space(2)
        PanelSectionHeader {
          text: "TDP LIMITS"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }
        Text {
          width: parent.width
          text: "Advanced exposes independent PL1, PL2, and PL3 limits."
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
      }

      ToggleSwitch {
        id: advancedSwitch
        anchors.verticalCenter: parent.verticalCenter
        checked: root.advancedTdp
        foreground: root.foreground
        onToggled: {
          root.advancedTdp = !root.advancedTdp
          root.dirty = true
        }
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(6)
      visible: !root.advancedTdp

      Row {
        width: parent.width
        spacing: Style.space(10)
        PanelSlider {
          width: parent.width - basicTdpValue.width - parent.spacing
          bar: root.bar
          value: root.tdpBasicDraft
          minimum: 5
          maximum: 75
          step: 1
          integer: true
          onMoved: function(next) { root.tdpBasicDraft = Math.round(next); root.dirty = true }
          onReleased: function(next) { root.tdpBasicDraft = Math.round(next); root.dirty = true }
        }
        Text {
          id: basicTdpValue
          width: Style.space(62)
          anchors.verticalCenter: parent.verticalCenter
          text: root.tdpBasicDraft + " W"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          horizontalAlignment: Text.AlignRight
        }
      }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      visible: root.advancedTdp

      NumberField {
        width: (parent.width - parent.spacing * 2) / 3
        fieldWidth: width
        label: "PL1 sustained"
        value: root.pl1Draft
        from: 5
        to: 93
        foreground: root.foreground
        fontFamily: root.fontFamily
        onModified: function(next) { root.pl1Draft = next; root.dirty = true; root.confirmHighTdp = false }
      }
      NumberField {
        width: (parent.width - parent.spacing * 2) / 3
        fieldWidth: width
        label: "PL2 short"
        value: root.pl2Draft
        from: 5
        to: 93
        foreground: root.foreground
        fontFamily: root.fontFamily
        onModified: function(next) { root.pl2Draft = next; root.dirty = true }
      }
      NumberField {
        width: (parent.width - parent.spacing * 2) / 3
        fieldWidth: width
        label: "PL3 fast"
        value: root.pl3Draft
        from: 5
        to: 93
        foreground: root.foreground
        fontFamily: root.fontFamily
        onModified: function(next) { root.pl3Draft = next; root.dirty = true }
      }
    }

    Text {
      width: parent.width
      visible: root.advancedTdp && root.highTdp
      text: "PL1 above 75 W requires --force. z13ctl applies and maintains a temperature-dependent fan floor before raising power."
      color: root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Button {
        width: (parent.width - parent.spacing) / 2
        text: root.confirmHighTdp ? "Confirm forced " + root.pl1Draft + " W" : "Save TDP"
        foreground: root.confirmHighTdp ? root.urgent : root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && !root.service.actionBusy
        onClicked: root.applyTdp()
      }
      Button {
        width: (parent.width - parent.spacing) / 2
        text: root.confirmTdpReset ? "Confirm TDP reset" : "Reset TDP"
        foreground: root.confirmTdpReset ? root.urgent : root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && !root.service.actionBusy
        onClicked: {
          if (!root.confirmTdpReset) root.confirmTdpReset = true
          else root.service.resetTdp(root.targetDraft)
        }
      }
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "FAN CURVE"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Text {
      width: parent.width
      text: "Both physical fans use the same eight-point curve. Temperatures must increase; fan PWM may only stay level or increase."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Text {
      width: parent.width
      visible: root.pl1Draft > 75
      text: "High-TDP safety floor active: at least 50% PWM at low temperature, ramping to 100% by 80°C. Points below that curve are raised before saving."
      color: root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    FanCurveEditor {
      width: parent.width
      bar: root.bar
      floorEnabled: root.pl1Draft > 75
      value: root.curveDraft
      onEdited: function(points) { root.curveDraft = points; root.dirty = true }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Button {
        width: (parent.width - parent.spacing) / 2
        text: "Save fan curve"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && Model.curveValid(root.curveDraft) && !root.service.actionBusy
        onClicked: root.service.setFanCurve(root.targetDraft, root.pl1Draft > 75 ? Model.applyFanFloor(root.curveDraft) : root.curveDraft)
      }
      Button {
        width: (parent.width - parent.spacing) / 2
        text: root.pl1Draft > 75 ? "Reset blocked above 75 W" : "Reset fans to auto"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && root.pl1Draft <= 75 && !root.service.actionBusy
        onClicked: root.service.resetFanCurve(root.targetDraft)
      }
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "CPU CURVE OPTIMIZER"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Text {
      width: parent.width
      visible: root.service && !root.service.undervoltAvailable
      text: "Undervolting is unavailable because the ryzen_smu kernel interface is not active."
      color: root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }

    Row {
      width: parent.width
      spacing: Style.space(10)
      enabled: root.service && root.service.undervoltAvailable

      PanelSlider {
        width: parent.width - uvValue.width - parent.spacing
        bar: root.bar
        value: root.undervoltDraft
        minimum: -40
        maximum: 0
        step: 1
        integer: true
        onMoved: function(next) { root.undervoltDraft = Math.round(next); root.dirty = true }
        onReleased: function(next) { root.undervoltDraft = Math.round(next); root.dirty = true }
      }
      Text {
        id: uvValue
        width: Style.space(76)
        anchors.verticalCenter: parent.verticalCenter
        text: root.undervoltDraft === 0 ? "Stock" : String(root.undervoltDraft)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        horizontalAlignment: Text.AlignRight
      }
    }

    Text {
      width: parent.width
      text: "Negative offsets can cause application crashes or system instability. Values are applied only when you press Save."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Button {
        width: (parent.width - parent.spacing) / 2
        text: "Save undervolt"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && root.service.undervoltAvailable && !root.service.actionBusy
        onClicked: root.service.setUndervolt(root.targetDraft, root.undervoltDraft)
      }
      Button {
        width: (parent.width - parent.spacing) / 2
        text: "Reset undervolt"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && root.service.undervoltAvailable && !root.service.actionBusy
        onClicked: root.service.resetUndervolt(root.targetDraft)
      }
    }
  }
}
