import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property string currentTab: "overview"
  property var tabs: []

  signal tabSelected(string tabId)

  readonly property var tabList: Array.isArray(root.tabs) ? root.tabs : []
  readonly property int activeIndex: {
    for (let i = 0; i < root.tabList.length; i++) {
      if (root.tabList[i] && root.tabList[i].id === root.currentTab) return i
    }
    return 0
  }
  readonly property real segmentWidth: root.tabList.length > 0 ? root.width / root.tabList.length : 0

  function badgeColor(tone) {
    if (tone === "urgent") return Commons.Color.urgent
    if (tone === "warning") return Commons.Color.warning
    if (tone === "accent") return Commons.Color.accent
    return Commons.Color.muted
  }

  implicitHeight: Style.space(32)
  implicitWidth: Style.space(360)

  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.popups.text, 0.04)
  }

  // Sliding active fill
  Rectangle {
    id: activeFill
    visible: root.tabList.length > 0
    width: Math.max(0, root.segmentWidth - Style.space(4))
    height: Math.max(0, root.height - Style.space(4))
    y: Style.space(2)
    x: (LayoutMirroring.enabled
      ? (root.tabList.length - 1 - root.activeIndex) * root.segmentWidth
      : root.activeIndex * root.segmentWidth) + Style.space(2)
    radius: Math.max(0, Style.cornerRadius - 1)
    color: Util.alpha(Commons.Color.accent, 0.14)

    Behavior on x {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    Behavior on width {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
  }

  Row {
    anchors.fill: parent

    Repeater {
      model: root.tabList.length

      Item {
        id: tabItem
        readonly property var entry: root.tabList[index] || ({})
        readonly property string tabId: String(entry.id || "")
        readonly property string tabLabel: String(entry.label || "")
        readonly property string badgeText: entry.badge !== undefined && entry.badge !== null ? String(entry.badge) : ""
        readonly property bool showBadge: badgeText !== "" && badgeText !== "0"
        readonly property string badgeTone: String(entry.tone || "muted")
        readonly property bool isActive: tabId === root.currentTab

        width: root.segmentWidth
        height: root.height

        Rectangle {
          anchors.fill: parent
          anchors.margins: Style.space(2)
          radius: Math.max(0, Style.cornerRadius - 1)
          color: tabMouse.containsMouse && !tabItem.isActive
            ? Util.alpha(Commons.Color.popups.text, 0.06)
            : "transparent"
          Behavior on color { ColorAnimation { duration: Style.duration(100) } }
        }

        Row {
          anchors.centerIn: parent
          spacing: Style.space(4)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: String(index + 1)
            textFormat: Text.PlainText
            color: tabItem.isActive
              ? Util.alpha(Commons.Color.accent, 0.8)
              : Util.alpha(Commons.Color.muted, 0.7)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tabItem.tabLabel
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: tabItem.isActive ? Commons.Color.popups.text : Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: tabItem.isActive
          }

          Rectangle {
            visible: tabItem.showBadge
            anchors.verticalCenter: parent.verticalCenter
            radius: Math.max(2, Style.cornerRadius)
            color: Util.alpha(root.badgeColor(tabItem.badgeTone), 0.20)
            implicitWidth: badgeLabel.implicitWidth + Style.space(6)
            implicitHeight: Math.max(Style.space(14), badgeLabel.implicitHeight + Style.space(2))

            Text {
              id: badgeLabel
              anchors.centerIn: parent
              text: tabItem.badgeText
              textFormat: Text.PlainText
              color: root.badgeColor(tabItem.badgeTone)
              font.family: Style.font.family
              font.pixelSize: Math.max(8, Style.font.caption - 1)
              font.bold: true
            }
          }
        }

        MouseArea {
          id: tabMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.tabSelected(tabItem.tabId)
        }
      }
    }
  }

  // Animated bottom underline indicator
  Rectangle {
    id: underline
    visible: root.tabList.length > 0
    height: Math.max(2, Style.space(2))
    width: Math.max(Style.space(16), root.segmentWidth - Style.space(16))
    y: root.height - height
    x: (LayoutMirroring.enabled
      ? (root.tabList.length - 1 - root.activeIndex) * root.segmentWidth
      : root.activeIndex * root.segmentWidth) + (root.segmentWidth - width) / 2
    radius: height / 2
    color: Commons.Color.accent

    Behavior on x {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    Behavior on width {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
  }
}
