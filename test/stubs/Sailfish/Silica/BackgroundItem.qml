import QtQuick 2.0
import "."
Item {
    id: bi
    property bool down: ma.pressed
    property bool highlighted: down
    signal clicked()
    height: 80
    Rectangle { anchors.fill: parent; color: Theme.highlightBackgroundColor; opacity: bi.highlighted ? 0.3 : 0 }
    MouseArea { id: ma; anchors.fill: parent; onClicked: bi.clicked() }
}
