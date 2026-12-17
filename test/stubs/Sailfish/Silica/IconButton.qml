import QtQuick 2.0
import "."
Item { id: ib; property alias icon: img; property bool highlighted; signal clicked(); width: 72; height: 72
  Rectangle { anchors.fill: parent; radius: 36; color: "transparent"; border.color: ib.highlighted ? "#87cefa" : "#666" }
  Image { id: img; anchors.centerIn: parent }
  MouseArea { anchors.fill: parent; onClicked: ib.clicked() } }
