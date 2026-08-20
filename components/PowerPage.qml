import QtQuick
import qs.Commons
import qs.Ui
import "../Model.js" as Model

Item {
  id: root

  property var service: null
  property QtObject bar: null
  property color foreground: bar ? bar.foreground : Color.foreground
  property color dim: Qt.darker(foreground, 1.5)
  property string fontFamily: bar ? bar.fontFamily : Style.font.family
  property int chargeDraft: service && service.batteryLimit > 0 ? service.batteryLimit : 80
  property bool autoswitchDraft: false
  property string acDraft: ""
  property string batteryDraft: ""
  property bool autoswitchPending: false
  readonly property var profiles: Model.profileOptions(service ? service.customProfiles : [], false)
  readonly property var autoswitchProfiles: Model.profileOptions(service ? service.customProfiles : [], true)
  readonly property bool inputActive: profileDropdown.popupOpen || acDropdown.popupOpen || batteryDropdown.popupOpen

  implicitHeight: content.implicitHeight

  function syncAutoswitch() {
    if (!service) return
    autoswitchDraft = service.autoswitch && service.autoswitch.enabled === true
    acDraft = service.autoswitch && service.autoswitch.ac ? String(service.autoswitch.ac) : ""
    batteryDraft = service.autoswitch && service.autoswitch.battery ? String(service.autoswitch.battery) : ""
  }

  function toggleAutoswitch() {
    if (!service || service.actionBusy) return
    var next = !autoswitchDraft
    var ac = acDraft
    var battery = batteryDraft
    if (next && ac === "" && battery === "") {
      ac = "performance"
      battery = "eco-15w"
    }
    autoswitchDraft = next
    acDraft = ac
    batteryDraft = battery
    autoswitchPending = true
    service.configureAutoswitch(next, ac, battery)
  }

  function updateAutoswitchTargets(ac, battery) {
    if (!service || service.actionBusy) return
    acDraft = String(ac || "")
    batteryDraft = String(battery || "")
    autoswitchPending = true
    service.configureAutoswitch(autoswitchDraft, acDraft, batteryDraft)
  }

  Connections {
    target: root.service
    function onAutoswitchChanged() { if (!root.autoswitchPending) root.syncAutoswitch() }
    function onBatteryLimitChanged() {
      if (root.service && root.service.batteryLimit > 0) root.chargeDraft = root.service.batteryLimit
    }
    function onActionFinished(success, _) {
      if (!root.autoswitchPending) return
      root.autoswitchPending = false
      if (!success) root.syncAutoswitch()
    }
  }

  Component.onCompleted: syncAutoswitch()

  Column {
    id: content
    width: parent.width
    spacing: Style.space(12)

    PanelSectionHeader {
      text: "PERFORMANCE PROFILE"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Dropdown {
      id: profileDropdown
      width: parent.width
      label: "Active profile"
      value: root.service ? root.service.profile : ""
      options: root.profiles
      foreground: root.foreground
      fontFamily: root.fontFamily
      onChanged: function(next) { if (root.service) root.service.setProfile(next) }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      InfoText { label: "Source"; value: root.service ? root.service.powerSource : "—" }
      InfoText { label: "Current TDP"; value: root.service ? Number(root.service.tdp.pl1_spl || 0) + " W" : "—" }
      InfoText { label: "Fan"; value: root.service ? root.service.fanRPM + " RPM" : "—" }
    }

    PanelSectionHeader {
      text: "LOW-POWER PRESETS"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Row {
      width: parent.width
      spacing: Style.space(6)

      Button {
        width: (parent.width - parent.spacing * 2) / 3
        text: "Eco · 15 W"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        active: root.service && root.service.profile === "eco-15w"
        enabled: root.service && !root.service.actionBusy
        onClicked: root.service.applyPowerPreset("eco")
      }

      Button {
        width: (parent.width - parent.spacing * 2) / 3
        text: "Daily · 40 W"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        active: root.service && root.service.profile === "daily-40w"
        enabled: root.service && !root.service.actionBusy
        onClicked: root.service.applyPowerPreset("daily")
      }

      Button {
        width: (parent.width - parent.spacing * 2) / 3
        text: "Perf · 70/86"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        active: root.service && root.service.profile === "performance"
        enabled: root.service && !root.service.actionBusy
        onClicked: root.service.applyPowerPreset("performance")
      }
    }

    Text {
      width: parent.width
      text: "Eco and Daily cap PL1, PL2, and PL3 at 15 W or 40 W. Performance keeps the firmware's 70 W sustained / 86 W boost limits. First use creates reusable named z13ctl profiles."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "BATTERY CHARGE LIMIT"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Row {
      width: parent.width
      spacing: Style.space(12)

      PanelSlider {
        width: parent.width - limitValue.width - parent.spacing
        bar: root.bar
        value: root.chargeDraft
        minimum: 40
        maximum: 100
        step: 1
        integer: true
        tickCount: 7
        onMoved: function(next) { root.chargeDraft = Math.round(next) }
        onReleased: function(next) {
          root.chargeDraft = Math.round(next)
          if (root.service) root.service.setBatteryLimit(root.chargeDraft)
        }
      }

      Text {
        id: limitValue
        width: Style.space(54)
        anchors.verticalCenter: parent.verticalCenter
        text: root.chargeDraft + "%"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        horizontalAlignment: Text.AlignRight
      }
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "SYSTEM TOGGLES"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    ToggleRow {
      title: "Panel overdrive"
      detail: "Faster pixel response; may increase ghosting"
      checked: root.service && root.service.panelOverdrive === 1
      busy: root.service && root.service.actionBusy
      onToggleRequested: if (root.service) root.service.setPanelOverdrive(root.service.panelOverdrive !== 1)
    }

    ToggleRow {
      title: "Boot sound"
      detail: "Play the firmware POST sound at startup"
      checked: root.service && root.service.bootSound === 1
      busy: root.service && root.service.actionBusy
      onToggleRequested: if (root.service) root.service.setBootSound(root.service.bootSound !== 1)
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "AC / BATTERY AUTOSWITCH"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    ToggleRow {
      title: "Enable z13ctl autoswitch"
      detail: "Apply selected profiles when the power source changes"
      checked: root.autoswitchDraft
      busy: root.service && root.service.actionBusy
      onToggleRequested: root.toggleAutoswitch()
    }

    Row {
      width: parent.width
      spacing: Style.space(8)

      Dropdown {
        id: acDropdown
        width: (parent.width - parent.spacing) / 2
        label: "On AC"
        value: root.acDraft
        options: root.autoswitchProfiles
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: root.service && !root.service.actionBusy
        onChanged: function(next) { root.updateAutoswitchTargets(next, root.batteryDraft) }
      }

      Dropdown {
        id: batteryDropdown
        width: (parent.width - parent.spacing) / 2
        label: "On battery"
        value: root.batteryDraft
        options: root.autoswitchProfiles
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: root.service && !root.service.actionBusy
        onChanged: function(next) { root.updateAutoswitchTargets(root.acDraft, next) }
      }
    }

    Text {
      width: parent.width
      text: "Omarchy also selects its base power-profiles-daemon mode on AC/battery changes. Custom z13ctl profiles overlay that base mode; keep stock targets aligned to avoid competing selections."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Text {
      width: parent.width
      text: "Changes apply immediately. Enabling with both targets unset defaults to Performance on AC and Eco · 15 W on battery."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }
  }

  component InfoText: Column {
    property string label: ""
    property string value: ""
    width: (parent.width - parent.spacing * 2) / 3
    spacing: Style.space(2)

    Text {
      width: parent.width
      text: parent.label.toUpperCase()
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      elide: Text.ElideRight
    }
    Text {
      width: parent.width
      text: parent.value
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }

  component ToggleRow: Row {
    property string title: ""
    property string detail: ""
    property bool checked: false
    property bool busy: false
    signal toggleRequested()
    width: parent.width
    spacing: Style.space(10)

    Column {
      width: parent.width - toggle.width - parent.spacing
      spacing: Style.space(2)
      Text {
        width: parent.width
        text: parent.parent.title
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }
      Text {
        width: parent.width
        text: parent.parent.detail
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }

    ToggleSwitch {
      id: toggle
      anchors.verticalCenter: parent.verticalCenter
      checked: parent.checked
      busy: parent.busy
      foreground: root.foreground
      onToggled: parent.toggleRequested()
    }
  }
}
