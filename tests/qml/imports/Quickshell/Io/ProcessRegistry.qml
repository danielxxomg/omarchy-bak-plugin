pragma Singleton
import QtQuick

QtObject {
  property var last: null
  property var history: []
  property var commands: []
  property int commandCount: 0

  function reset() {
    last = null
    history = []
    commands = []
    commandCount = 0
  }

  function record(proc, argv) {
    last = proc
    const copy = Array.isArray(argv) ? argv.slice() : []
    history = history.concat([proc])
    commands = commands.concat([copy])
    commandCount += 1
  }
}
