import QtQuick 2.0
import "."
MouseArea { id: sw; property bool checked; property bool automaticCheck: true; property bool highlighted; property bool busy
  width: 70; height: 70
  Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: sw.checked ? "#87cefa" : "transparent"; border.width: 2; border.color: sw.highlighted ? "#87cefa" : "#999" } }
