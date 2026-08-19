import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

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
  readonly property string statusLine: {
    if (!z13.installed) return "z13ctl is not installed"
    if (!z13.daemonAvailable) return z13.lastError || "z13ctl daemon unavailable"
    return profileText + " · " + z13.powerSource + " · " + z13.temperature + "°C"
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) z13.refresh()

  Service {
    id: z13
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
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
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

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "LIVE STATUS"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          InfoRow { label: "Profile"; value: root.profileText }
          InfoRow { label: "Power source"; value: z13.powerSource }
          InfoRow { label: "APU temperature"; value: z13.temperature > 0 ? z13.temperature + "°C" : "—" }
          InfoRow { label: "Fan speed"; value: z13.fanRPM >= 0 ? z13.fanRPM + " RPM" : "—" }
          InfoRow { label: "TDP"; value: Number(z13.tdp.pl1_spl || 0) + " / " + Number(z13.tdp.pl2_sppt || 0) + " / " + Number(z13.tdp.fppt || 0) + " W" }
          InfoRow { label: "Charge limit"; value: z13.batteryLimit > 0 ? z13.batteryLimit + "%" : "—" }

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "HEALTH"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          InfoRow { label: "z13ctl"; value: z13.installed ? "v" + z13.version : "Missing" }
          InfoRow { label: "Daemon"; value: z13.daemonAvailable ? "Connected" : "Unavailable" }
          InfoRow { label: "Keyboard"; value: z13.hasKeyboard ? "Ready" : (z13.permissionDenied ? "Permission denied" : "Not found") }
          InfoRow { label: "Lightbar"; value: z13.hasLightbar ? "Ready" : (z13.permissionDenied ? "Permission denied" : "Not found") }
          InfoRow { label: "Undervolt"; value: z13.undervoltAvailable ? "Available" : "Unavailable" }

          Text {
            width: parent.width
            visible: z13.lastError !== ""
            text: z13.lastError
            color: bar ? bar.urgent : Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              width: (parent.width - parent.spacing) / 2
              text: z13.refreshing ? "Refreshing…" : "Refresh"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              enabled: !z13.refreshing
              onClicked: z13.refresh()
            }

            Button {
              width: (parent.width - parent.spacing) / 2
              text: "Start daemon"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              enabled: !z13.actionBusy && !z13.daemonAvailable
              onClicked: z13.startDaemon()
            }
          }
        }
      }
    }
  }

  component InfoRow: Row {
    property string label: ""
    property string value: ""
    width: parent ? parent.width : 0
    spacing: Style.space(8)

    Text {
      width: Math.max(0, parent.width * 0.48)
      text: parent.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Text {
      width: Math.max(0, parent.width * 0.52 - parent.spacing)
      text: parent.value
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
    }
  }
}
