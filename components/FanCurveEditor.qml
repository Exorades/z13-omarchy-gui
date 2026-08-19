import QtQuick
import qs.Commons
import qs.Ui
import "../Model.js" as Model

Item {
  id: root

  property var value: Model.normalizeCurve([])
  property bool floorEnabled: false
  property QtObject bar: null
  property color foreground: bar ? bar.foreground : Color.foreground
  property string fontFamily: bar ? bar.fontFamily : Style.font.family
  signal edited(var points)

  implicitHeight: curveColumn.implicitHeight

  function pointAt(index) {
    var points = Model.normalizeCurve(value)
    if (floorEnabled) points = Model.applyFanFloor(points)
    return points[index]
  }

  function updatePoint(index, key, nextValue) {
    var points = Model.normalizeCurve(value)
    var copy = []
    for (var i = 0; i < points.length; i++)
      copy.push({ temp: points[i].temp, pwm: points[i].pwm })
    copy[index][key] = Number(nextValue)
    var next = Model.normalizeCurve(copy)
    if (floorEnabled) next = Model.applyFanFloor(next)
    edited(next)
  }

  Column {
    id: curveColumn
    width: parent.width
    spacing: Style.space(6)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        width: Style.space(28)
        text: "#"
        color: root.foreground
        opacity: 0.55
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
      Text {
        width: (parent.width - Style.space(28) - parent.spacing * 3) * 0.42
        text: "TEMPERATURE"
        color: root.foreground
        opacity: 0.55
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }
      Text {
        width: (parent.width - Style.space(28) - parent.spacing * 3) * 0.42
        text: "FAN PWM"
        color: root.foreground
        opacity: 0.55
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }
      Text {
        width: Math.max(0, parent.width * 0.12)
        text: "%"
        color: root.foreground
        opacity: 0.55
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        horizontalAlignment: Text.AlignRight
      }
    }

    Repeater {
      model: 8

      Row {
        required property int index
        width: curveColumn.width
        spacing: Style.space(8)

        Text {
          width: Style.space(28)
          anchors.verticalCenter: parent.verticalCenter
          text: String(index + 1)
          color: root.foreground
          opacity: 0.7
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        NumberField {
          width: (parent.width - Style.space(28) - parent.spacing * 3) * 0.42
          fieldWidth: width
          value: root.pointAt(index).temp
          from: 35
          to: 105
          foreground: root.foreground
          fontFamily: root.fontFamily
          onModified: function(nextValue) { root.updatePoint(index, "temp", nextValue) }
        }

        NumberField {
          width: (parent.width - Style.space(28) - parent.spacing * 3) * 0.42
          fieldWidth: width
          value: root.pointAt(index).pwm
          from: 0
          to: 255
          foreground: root.foreground
          fontFamily: root.fontFamily
          onModified: function(nextValue) { root.updatePoint(index, "pwm", nextValue) }
        }

        Text {
          width: Math.max(0, parent.width * 0.12)
          anchors.verticalCenter: parent.verticalCenter
          text: Model.pwmPercent(root.pointAt(index).pwm) + "%"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          horizontalAlignment: Text.AlignRight
        }
      }
    }
  }
}
