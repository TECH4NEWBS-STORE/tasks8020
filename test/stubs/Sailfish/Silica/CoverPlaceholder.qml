import QtQuick 2.0
import "."
Item { property alias text: l.text; property alias icon: img; anchors.fill: parent
  Image { id: img } Text { id: l; anchors.centerIn: parent; color: "white" } }
