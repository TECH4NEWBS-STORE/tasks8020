import QtQuick 2.0
import "."
Item { property alias text: t.text; width: parent ? parent.width : 480; height: 56
  Text { id: t; anchors.right: parent.right; anchors.rightMargin: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; color: "#87cefa"; font.pixelSize: 24 } }
