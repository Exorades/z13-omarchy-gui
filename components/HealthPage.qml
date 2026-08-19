import QtQuick
import qs.Commons
import qs.Ui

Item {
  id: root

  property var service: null
  property QtObject bar: null
  property color foreground: bar ? bar.foreground : Color.foreground
  property color urgent: bar ? bar.urgent : Color.urgent
  property color dim: Qt.darker(foreground, 1.5)
  property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool inputActive: false

  implicitHeight: content.implicitHeight

  Column {
    id: content
    width: parent.width
    spacing: Style.space(12)

    PanelSectionHeader {
      text: "RUNTIME"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    HealthRow { label: "z13ctl"; value: root.service && root.service.installed ? "v" + root.service.version : "Missing"; good: root.service && root.service.installed }
    HealthRow { label: "Daemon socket"; value: root.service && root.service.daemonAvailable ? "Connected" : "Unavailable"; good: root.service && root.service.daemonAvailable }
    HealthRow { label: "State events"; value: root.service && root.service.subscriptionReady ? "Subscribed" : "Disconnected"; good: root.service && root.service.subscriptionReady }
    HealthRow { label: "Power source"; value: root.service ? root.service.powerSource : "—"; good: true }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "HARDWARE ACCESS"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    HealthRow { label: "Aura keyboard"; value: root.service && root.service.hasKeyboard ? "Ready" : (root.service && root.service.permissionDenied ? "Permission denied" : "Not found"); good: root.service && root.service.hasKeyboard }
    HealthRow { label: "Rear lightbar"; value: root.service && root.service.hasLightbar ? "Ready" : (root.service && root.service.permissionDenied ? "Permission denied" : "Not found"); good: root.service && root.service.hasLightbar }
    HealthRow { label: "Fan curve"; value: root.service && root.service.fanCurve && root.service.fanCurve.points ? "Available" : "Unavailable"; good: root.service && root.service.fanCurve && root.service.fanCurve.points }
    HealthRow { label: "TDP controls"; value: root.service && Number(root.service.tdp.pl1_spl || 0) > 0 ? "Available" : "Unavailable"; good: root.service && Number(root.service.tdp.pl1_spl || 0) > 0 }
    HealthRow { label: "CPU undervolt"; value: root.service && root.service.undervoltAvailable ? "Available" : "ryzen_smu unavailable"; good: root.service && root.service.undervoltAvailable }
    HealthRow { label: "Panel overdrive"; value: root.service ? (root.service.panelOverdrive === 1 ? "Enabled" : "Available") : "—"; good: root.service !== null }
    HealthRow { label: "Boot sound"; value: root.service ? (root.service.bootSound === 1 ? "Enabled" : "Available") : "—"; good: root.service !== null }

    Text {
      width: parent.width
      visible: root.service && root.service.lastError !== ""
      text: root.service ? root.service.lastError : ""
      color: root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }

    Text {
      width: parent.width
      visible: root.service && root.service.actionStatus !== ""
      text: root.service ? root.service.actionStatus : ""
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }

    Row {
      width: parent.width
      spacing: Style.space(8)
      Button {
        width: startDaemonButton.visible ? (parent.width - parent.spacing) / 2 : parent.width
        text: root.service && root.service.refreshing ? "Refreshing…" : "Refresh all"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: root.service && !root.service.refreshing
        onClicked: root.service.refresh()
      }
      Button {
        id: startDaemonButton
        visible: root.service && !root.service.daemonAvailable
        width: visible ? (parent.width - parent.spacing) / 2 : 0
        text: root.service && root.service.actionBusy ? "Starting daemon…" : "Start daemon"
        foreground: root.foreground
        fontFamily: root.fontFamily
        bordered: true
        enabled: visible && !root.service.actionBusy
        onClicked: root.service.startDaemon()
      }
    }

    PanelSeparator { foreground: root.foreground }

    PanelSectionHeader {
      text: "ONE-TIME DEVICE SETUP"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Text {
      width: parent.width
      text: "The plugin never elevates privileges. If HID or sysfs access is denied, run this in a terminal:"
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    Rectangle {
      width: parent.width
      implicitHeight: setupCommand.implicitHeight + Style.space(20)
      radius: Style.cornerRadius
      color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
      border.width: 1
      border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.2)

      Text {
        id: setupCommand
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Style.space(10)
        text: "sudo z13ctl setup --group input"
        color: root.foreground
        font.family: "monospace"
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WrapAnywhere
      }
    }

    Text {
      width: parent.width
      text: "Undervolt support additionally requires ryzen_smu-dkms-git and a loaded ryzen_smu module."
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }
  }

  component HealthRow: Row {
    property string label: ""
    property string value: ""
    property bool good: false
    width: parent.width
    spacing: Style.space(8)

    Text {
      width: parent.width * 0.5
      text: parent.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
    Text {
      width: parent.width * 0.5 - parent.spacing
      text: parent.value
      color: parent.good ? root.foreground : root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
    }
  }
}
