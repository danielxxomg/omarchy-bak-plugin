pragma Singleton
import QtQuick

QtObject {
  property real cornerRadius: 6
  property real normalBorderWidth: 1
  property bool reduceMotion: true
  property var easeOut: [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]
  property var bar: ({ iconCanvas: 16, iconFont: 14, iconSize: 14, iconSlot: 24 })
  property var font: ({
    family: "sans-serif",
    body: 13,
    bodySmall: 12,
    caption: 11,
    heading: 16,
    icon: 16,
    iconLarge: 20,
    iconSmall: 12,
    subtitle: 14,
    title: 15
  })
  property var spacing: ({
    hairline: 1,
    xxs: 2,
    xs: 4,
    sm: 6,
    md: 8,
    lg: 12,
    xl: 16
  })

  function duration(ms) { return 0 }
  function space(n) { return n }
  function hoverFillFor(fg, accent) { return "#223344" }
  function normalFillFor(fg, accent) { return "transparent" }
  function selectionFillFor(fg, accent) { return "#334455" }
}
