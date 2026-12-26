pragma Singleton
import QtQuick

QtObject {
  property color accent: "#38bdf8"
  property color background: "#111827"
  property color foreground: "#f9fafb"
  property color muted: "#9ca3af"
  property color urgent: "#ef4444"
  property color warning: "#f59e0b"
  property var bar: ({ background: "#111827", text: "#f9fafb" })
  property var popups: ({ background: "#1f2937", text: "#f9fafb" })
}
