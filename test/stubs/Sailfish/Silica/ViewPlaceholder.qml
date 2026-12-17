import QtQuick 2.0
import "."
Item {
    property bool enabled
    property string text; property string hintText
    visible: enabled
    width: 480; height: 300; y: 100
    Column { anchors.centerIn: parent; width: parent.width - 48
        Text { width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; text: parent.parent.text; color: "#87cefa"; font.pixelSize: 40 }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.parent.hintText; color: "#aaa"; font.pixelSize: 24 } }
}
