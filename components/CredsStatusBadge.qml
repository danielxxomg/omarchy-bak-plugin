import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../BakParsers.js" as BakParsers

Column {
  id: root

  property bool credsEnabled: false
  property string credsEnabledAt: ""
  property int titleSize: Style.font.body
  property bool titleBold: true
  property string enabledFallbackText: "Tier-1 credential files are included in backups."
  property string disabledText: "OFF (recommended). Enabling requires explicit confirmation."
  property color subtleText: Util.alpha(Commons.Color.popups.text, 0.78)

  spacing: Style.spacing.xxs

  Row {
    spacing: Style.spacing.sm

    Text {
      textFormat: Text.PlainText
      text: "Include credentials"
      color: Commons.Color.foreground
      font.family: Style.font.family
      font.pixelSize: root.titleSize
      font.bold: root.titleBold
      anchors.verticalCenter: parent.verticalCenter
    }

    Rectangle {
      radius: Style.cornerRadius
      color: Util.alpha(root.credsEnabled ? Commons.Color.warning : Commons.Color.accent, 0.16)
      implicitWidth: statePillText.implicitWidth + Style.spacing.md * 2
      implicitHeight: statePillText.implicitHeight + Style.spacing.hairline * 2
      anchors.verticalCenter: parent.verticalCenter

      Text {
        id: statePillText
        textFormat: Text.PlainText
        anchors.centerIn: parent
        color: root.credsEnabled ? Commons.Color.warning : Commons.Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
        text: root.credsEnabled ? "ON" : "OFF"
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    width: parent.width
    wrapMode: Text.Wrap
    color: root.subtleText
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    text: root.credsEnabled
      ? (root.credsEnabledAt !== ""
         ? "Enabled at " + BakParsers.shortTimestamp(root.credsEnabledAt)
         : root.enabledFallbackText)
      : root.disabledText
  }
}
