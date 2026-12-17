import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Lists every key the app receives, with its code. Hold Back (or press it twice) to leave.
Page {
    id: page
    DeferredBack { id: back; page: page }
    property int backs: 0
    Timer { id: backReset; interval: 1500; onTriggered: page.backs = 0 }

    Component.onCompleted: KeyRouter.clearLog()

    function handleKey(k, pressed, autoRepeat, inText) {
        if (pressed || autoRepeat) return
        if (k === Qt.Key_Back || k === Qt.Key_Escape) {
            backs++
            backReset.restart()
            if (backs >= 2) back.trigger()
        }
    }

    CompactHeader {
        id: header
        title: qsTr("Key tester")
        description: qsTr("Press keys. Press Back twice to leave.")
    }
    SilicaListView {
        anchors { top: header.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        model: KeyRouter.log
        delegate: Label {
            x: Theme.horizontalPageMargin
            width: ListView.view.width - 2 * Theme.horizontalPageMargin
            text: modelData
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: index === 0 ? Theme.highlightColor : Theme.secondaryColor

        }
        ViewPlaceholder {
            enabled: KeyRouter.log.length === 0
            text: qsTr("Press any key")
        }
    }
}
