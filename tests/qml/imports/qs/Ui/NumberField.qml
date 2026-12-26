import QtQuick

Item {
  id: root
  property string label: ""
  property int from: 0
  property int to: 100
  property int stepSize: 1
  property int value: 0
  property real fieldWidth: 100
  readonly property var field: fieldWrap

  signal modified(int nextValue)

  implicitWidth: fieldWidth
  implicitHeight: 28

  Item {
    id: fieldWrap
    readonly property alias contentItem: inputItem

    TextInput {
      id: inputItem
      text: String(root.value)
      onTextEdited: {
        const parsed = Number(text)
        if (Number.isFinite(parsed)) root.modified(Math.round(parsed))
      }
    }
  }
}
