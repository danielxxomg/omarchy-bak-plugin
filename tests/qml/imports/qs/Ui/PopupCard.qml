import QtQuick

Item {
  required property Item anchorItem
  required property var bar
  property var owner: null
  property bool open: false
  property real availableCardHeight: 600
  property real verticalContentInset: 24
  property real contentWidth: 440
  property real contentHeight: 400

  function fittedContentWidth(minW, maxW) { return maxW }
  function fittedContentHeight(h, cap) { return Math.min(h, cap) }
  function close() { open = false }
}
