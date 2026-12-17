import QtQuick 2.0
import "."
FocusScope {
    property string label; property string placeholderText
    property alias text: input.text
    property alias cursorPosition: input.cursorPosition
    width: 480; height: Math.max(100, input.contentHeight + 60)
    TextEdit { id: input; focus: true; x: 24; y: 16; width: parent.width - 48; color: "white"; font.pixelSize: 28; wrapMode: TextEdit.Wrap
        Text { visible: !parent.text; text: parent.parent.placeholderText; color: "#777"; font.pixelSize: 28 } }
    Rectangle { x: 24; y: parent.height - 42; width: parent.width - 48; height: 2; color: parent.activeFocus ? "#87cefa" : "#555" }
}
