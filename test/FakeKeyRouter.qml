pragma Singleton
import QtQuick 2.0
QtObject {
    signal key(int key, bool pressed, bool autoRepeat, bool inText)
    property var log: []
    function clearLog() { log = [] }
}
