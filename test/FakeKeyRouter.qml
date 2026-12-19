pragma Singleton
import QtQuick 2.0
QtObject {
    signal key(int key, bool pressed, bool autoRepeat, bool inText)
    property bool backToSystem: false
    property var log: []
    function clearLog() { log = [] }
}
