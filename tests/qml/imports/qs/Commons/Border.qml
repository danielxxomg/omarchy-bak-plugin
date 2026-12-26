pragma Singleton
import QtQuick

QtObject {
  function controlSpec(state, fg, accent) {
    return { state: state, color: fg, accent: accent }
  }
}
