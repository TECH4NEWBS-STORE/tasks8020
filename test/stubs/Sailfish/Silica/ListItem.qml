import QtQuick 2.0
import "."
BackgroundItem { property real contentHeight: 80; height: contentHeight; property var menu
  function remorseAction(text, action, timeout) { action() } }
