pragma Singleton
import QtQuick

QtObject {
  function alpha(c, a) {
    return Qt.rgba(c.r !== undefined ? c.r : 1, c.g !== undefined ? c.g : 1, c.b !== undefined ? c.b : 1, a)
  }
}
