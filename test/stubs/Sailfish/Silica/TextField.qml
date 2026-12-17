import QtQuick 2.0
import "."
FocusScope {
    property string label; property string placeholderText
    property alias text: input.text
    property alias echoMode: input.echoMode
    property alias cursorPosition: input.cursorPosition
    property int inputMethodHints
    width: 480; height: 100
    TextInput { id: input; focus: true; x: 24; y: 16; width: parent.width - 48; color: "white"; font.pixelSize: 32
        Text { visible: !parent.text; text: parent.parent.placeholderText; color: "#777"; font.pixelSize: 32 } }
    Rectangle { x: 24; y: 58; width: parent.width - 48; height: 2; color: parent.activeFocus ? "#87cefa" : "#555" }
    Text { x: 24; y: 64; text: parent.label; color: "#999"; font.pixelSize: 22 }
}
