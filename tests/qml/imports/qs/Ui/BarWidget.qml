import QtQuick

Item {
  property var bar: null
  property string moduleName: ""
  property bool vertical: false
  property real barSize: 28
  property var settings: ({})

  function setting(key, fallback) {
    if (settings && Object.prototype.hasOwnProperty.call(settings, key)) {
      return settings[key]
    }
    return fallback
  }
}
