import QtQuick

QtObject {
  property var window: null
  function qmlAttachedProperties(obj) {
    return windowObj
  }
  property QtObject windowObj: QtObject {
    property var window: null
  }
}
