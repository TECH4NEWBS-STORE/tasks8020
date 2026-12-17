import QtQuick 2.0
import "."
Rectangle {
    color: "#0b1622"
    width: 480; height: 640
    property var initialPage
    property var cover
    property int allowedOrientations
    property alias pageStack: stackImpl
    PageStack { id: stackImpl; anchors.fill: parent }
    function activate() {}
    Component.onCompleted: stackImpl.push(initialPage)
}
