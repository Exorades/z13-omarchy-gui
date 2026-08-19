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

  property string deviceDraft: ""
  property string modeDraft: "static"
  property string speedDraft: "normal"
  property string colorDraft: "FF0000"
  property string color2Draft: "000000"
  property int brightnessDraft: 3
  property bool dirty: false

  readonly property var deviceOptions: {
    var options = [{ value: "", label: "Keyboard + lightbar" }]
    if (service && service.hasKeyboard) options.push({ value: "keyboard", label: "Keyboard" })
    if (service && service.hasLightbar) options.push({ value: "lightbar", label: "Rear lightbar" })
    return options
  }
  readonly property var modeOptions: [
    { value: "static", label: "Static" },
    { value: "breathe", label: "Breathe" },
    { value: "cycle", label: "Cycle" },
    { value: "rainbow", label: "Rainbow" },
    { value: "strobe", label: "Strobe" }
  ]
  readonly property var speedOptions: [
    { value: "slow", label: "Slow" },
    { value: "normal", label: "Normal" },
    { value: "fast", label: "Fast" }
  ]
  readonly property bool inputActive: deviceDropdown.popupOpen || colorOne.activeFocus || colorTwo.activeFocus

  implicitHeight: content.implicitHeight

  function syncDrafts(force) {
    if (!service || (dirty && force !== true)) return
    var state = service.lightingState(deviceDraft) || ({})
    modeDraft = Model.normalizeMode(state.mode)
    speedDraft = Model.normalizeSpeed(state.speed)
    colorDraft = Model.normalizeColor(state.color, "FF0000")
    color2Draft = Model.normalizeColor(state.color2, "000000")
    brightnessDraft = Model.clampInt(state.brightness, 0, 3, 3)
    dirty = false
  }

  function apply() {
    if (!service) return
    service.applyLighting(deviceDraft, modeDraft, colorDraft, color2Draft, speedDraft, brightnessDraft)
  }

  Connections {
    target: root.service
    function onLightingChanged() { root.syncDrafts(false) }
    function onDeviceLightingChanged() { root.syncDrafts(false) }
    function onActionFinished(success, _) {
      if (success) {
        root.dirty = false
        syncTimer.restart()
      }
    }
  }

  Timer {
    id: syncTimer
    interval: 500
    repeat: false
    onTriggered: root.syncDrafts(true)
  }

  Component.onCompleted: syncDrafts(true)
  onDeviceDraftChanged: syncDrafts(true)

  Column {
    id: content
    width: parent.width
    spacing: Style.space(12)

    PanelSectionHeader {
      text: "LIGHTING ZONE"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Dropdown {
      id: deviceDropdown
      width: parent.width
      label: "Target"
      value: root.deviceDraft
      options: root.deviceOptions
      foreground: root.foreground
      fontFamily: root.fontFamily
      onChanged: function(next) { root.deviceDraft = next }
    }

    PanelSectionHeader {
      text: "BRIGHTNESS"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Row {
      width: parent.width
      spacing: Style.space(10)

      PanelSlider {
        width: parent.width - brightnessValue.width - parent.spacing
        bar: root.bar
        value: root.brightnessDraft
        minimum: 0
        maximum: 3
        step: 1
        integer: true
        tickCount: 4
        onMoved: function(next) { root.brightnessDraft = Math.round(next); root.dirty = true }
        onReleased: function(next) {
          root.brightnessDraft = Math.round(next)
          root.dirty = true
          if (root.service) root.service.setLightingBrightness(root.deviceDraft, root.brightnessDraft)
        }
      }

      Text {
        id: brightnessValue
        width: Style.space(74)
        anchors.verticalCenter: parent.verticalCenter
        text: Model.brightnessLabel(root.brightnessDraft)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        horizontalAlignment: Text.AlignRight
      }
    }

    PanelSectionHeader {
      text: "EFFECT"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    ButtonGroup {
      width: parent.width
      options: root.modeOptions
      value: root.modeDraft
      foreground: root.foreground
      background: Color.background
      accent: Color.accent
      fontFamily: root.fontFamily
      onChanged: function(next) { root.modeDraft = next; root.dirty = true }
    }

    Column {
      width: parent.width
      spacing: Style.space(8)
      visible: Model.modeUsesSpeed(root.modeDraft)

      PanelSectionHeader {
        text: "ANIMATION SPEED"
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      ButtonGroup {
        width: parent.width
        options: root.speedOptions
        value: root.speedDraft
        foreground: root.foreground
        background: Color.background
        accent: Color.accent
        fontFamily: root.fontFamily
        onChanged: function(next) { root.speedDraft = next; root.dirty = true }
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(8)
      visible: Model.modeUsesColor(root.modeDraft)

      PanelSectionHeader {
        text: Model.modeUsesColor2(root.modeDraft) ? "PRIMARY COLOR" : "COLOR"
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      Row {
        width: parent.width
        spacing: Style.space(8)

        Rectangle {
          width: Style.spacing.controlHeight
          height: Style.spacing.controlHeight
          radius: Style.cornerRadius
          color: "#" + Model.normalizeColor(root.colorDraft, "FF0000")
          border.width: 1
          border.color: root.foreground
        }

        TextField {
          id: colorOne
          width: parent.width - Style.spacing.controlHeight - parent.spacing
          text: root.colorDraft
          placeholderText: "RRGGBB"
          foreground: root.foreground
          maximumLength: 7
          onTextChanged: {
            if (/^#?[0-9A-Fa-f]{6}$/.test(text.trim())) {
              root.colorDraft = Model.normalizeColor(text, root.colorDraft)
              root.dirty = true
            }
          }
          onEditingFinished: text = root.colorDraft
        }
      }

      Grid {
        width: parent.width
        columns: 9
        columnSpacing: Style.space(6)
        rowSpacing: Style.space(6)

        Repeater {
          model: Model.colorPresets
          Rectangle {
            required property var modelData
            width: Math.max(Style.space(30), (content.width - Style.space(6) * 8) / 9)
            height: Style.space(34)
            radius: Style.cornerRadius
            color: "#" + modelData.value
            border.width: root.colorDraft === modelData.value ? 3 : 1
            border.color: root.foreground

            TapHandler {
              onTapped: {
                root.colorDraft = modelData.value
                root.dirty = true
              }
            }
          }
        }
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(8)
      visible: Model.modeUsesColor2(root.modeDraft)

      PanelSectionHeader {
        text: "SECONDARY COLOR"
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      Row {
        width: parent.width
        spacing: Style.space(8)
        Rectangle {
          width: Style.spacing.controlHeight
          height: Style.spacing.controlHeight
          radius: Style.cornerRadius
          color: "#" + Model.normalizeColor(root.color2Draft, "000000")
          border.width: 1
          border.color: root.foreground
        }
        TextField {
          id: colorTwo
          width: parent.width - Style.spacing.controlHeight - parent.spacing
          text: root.color2Draft
          placeholderText: "RRGGBB"
          foreground: root.foreground
          maximumLength: 7
          onTextChanged: {
            if (/^#?[0-9A-Fa-f]{6}$/.test(text.trim())) {
              root.color2Draft = Model.normalizeColor(text, root.color2Draft)
              root.dirty = true
            }
          }
          onEditingFinished: text = root.color2Draft
        }
      }
    }

    Row {
      width: parent.width
      spacing: Style.space(8)

      Button {
        width: (parent.width - parent.spacing) * 0.65
        text: "Apply lighting"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && !root.service.actionBusy
        onClicked: root.apply()
      }

      Button {
        width: (parent.width - parent.spacing) * 0.35
        text: "Off"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && !root.service.actionBusy
        onClicked: root.service.turnLightingOff(root.deviceDraft)
      }
    }
  }
}
