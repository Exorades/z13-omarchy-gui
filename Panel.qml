import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model
import "components" as Components

Panel {
  id: root
  moduleName: "io.github.exorades.z13ctl"
  ipcTarget: "io.github.exorades.z13ctl"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool showProfileLabel: settings && settings.showProfileLabel === true
  readonly property string profileText: Model.profileLabel(z13.profile)
  property string currentPage: "power"
  readonly property var pageOptions: [
    { value: "power", label: "Power" },
    { value: "tuning", label: "Tuning" },
    { value: "lighting", label: "Lighting" },
    { value: "health", label: "Health" }
  ]
  readonly property string statusLine: {
    if (!z13.installed) return "z13ctl is not installed"
    if (!z13.daemonAvailable) return z13.lastError || "z13ctl daemon unavailable"
    return profileText + " · " + z13.powerSource + " · " + z13.temperature + "°C"
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) z13.refresh()
  onCurrentPageChanged: if (panelFlick) panelFlick.contentY = 0

  Service {
    id: z13
    panelOpen: root.opened
    onGuiToggleRequested: root.toggle()
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { z13.refresh(); return "ok" }
    function status(): string { return root.statusLine }
    function startDaemon(): string { return z13.startDaemon() ? "queued" : "busy" }
    function setPowerPreset(preset: string): string {
      var value = String(preset || "").toLowerCase()
      if (["eco", "daily", "performance"].indexOf(value) < 0) return "unknown preset"
      return z13.applyPowerPreset(value) ? "queued" : "busy"
    }
    function setAutoswitch(enabled: string, ac: string, battery: string): string {
      var value = String(enabled || "").toLowerCase()
      if (value !== "true" && value !== "false" && value !== "on" && value !== "off") return "invalid state"
      var on = value === "true" || value === "on"
      return z13.configureAutoswitch(on, ac, battery) ? "queued" : "busy"
    }
    function openPage(page: string): string {
      var value = String(page || "").toLowerCase()
      if (["power", "tuning", "lighting", "health"].indexOf(value) < 0) return "unknown page"
      root.currentPage = value
      root.open()
      return "ok"
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Model.profileIcon(z13.profile) + (root.showProfileLabel ? " " + root.profileText : "")
    slotSize: Style.bar.iconSlot * (root.showProfileLabel ? 2 : 1)
    foreground: root.barForeground
    useActiveColor: false
    tooltipText: root.statusLine + (z13.daemonAvailable ? " · " + z13.fanRPM + " RPM · PL1 " + Number(z13.tdp.pl1_spl || 0) + "W" : "")
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) z13.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(680))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: powerPage.inputActive || tuningPage.inputActive || lightingPage.inputActive
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
          id: contentColumn
          width: parent.width
          spacing: Style.space(14)

          PanelHero {
            width: parent.width
            title: "Z13 Control"
            meta: root.statusLine
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Text {
                text: Model.profileIcon(z13.profile)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
          }

          ButtonGroup {
            width: parent.width
            options: root.pageOptions
            value: root.currentPage
            foreground: root.foreground
            background: Color.background
            accent: Color.accent
            fontFamily: root.fontFamily
            onChanged: function(next) { root.currentPage = next }
          }

          Text {
            width: parent.width
            visible: root.currentPage !== "health" && (z13.actionStatus !== "" || z13.lastError !== "")
            text: z13.actionStatus !== "" ? z13.actionStatus : z13.lastError
            color: z13.lastError !== "" ? (bar ? bar.urgent : Color.urgent) : root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          PanelSeparator { foreground: root.foreground }

          Components.PowerPage {
            id: powerPage
            width: parent.width
            service: z13
            bar: root.bar
            visible: root.currentPage === "power"
            height: visible ? implicitHeight : 0
          }

          Components.TuningPage {
            id: tuningPage
            width: parent.width
            service: z13
            bar: root.bar
            visible: root.currentPage === "tuning"
            height: visible ? implicitHeight : 0
          }

          Components.LightingPage {
            id: lightingPage
            width: parent.width
            service: z13
            bar: root.bar
            visible: root.currentPage === "lighting"
            height: visible ? implicitHeight : 0
          }

          Components.HealthPage {
            id: healthPage
            width: parent.width
            service: z13
            bar: root.bar
            visible: root.currentPage === "health"
            height: visible ? implicitHeight : 0
          }
        }
      }
    }
  }

}
