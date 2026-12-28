import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Util.js" as Util

Page {
    id: page
    DeferredBack { id: back; page: page }

    function handleKey(k, pressed, autoRepeat, inText) {
        var step = Theme.itemSizeSmall * 2
        if (pressed) {
            if (k === Qt.Key_Down) flick.contentY = Math.min(flick.contentY + step, Math.max(0, flick.contentHeight - flick.height))
            else if (k === Qt.Key_Up) flick.contentY = Math.max(0, flick.contentY - step)
            else if (!autoRepeat && (k === Qt.Key_Left || Util.isOk(k))) back.trigger()
        } else if (Util.isBack(k) && !autoRepeat) {
            back.trigger()
        }
    }

    CompactHeader { id: header; title: qsTr("Keys"); description: "Tasks8020 " + Qt.application.version }

    SilicaFlickable {
        id: flick
        anchors { top: header.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        contentHeight: col.height + Theme.paddingLarge
        clip: true
        Behavior on contentY { NumberAnimation { duration: 100 } }

        Column {
            id: col
            width: parent.width

            Repeater {
                model: [
                    ["", qsTr("Task list")],
                    ["↑ ↓", qsTr("Move")],
                    ["OK / 5", qsTr("Tick off / un-tick")],
                    ["→ / 9", qsTr("Edit task")],
                    ["← / Back", qsTr("Back")],
                    ["1", qsTr("New task")],
                    ["3", qsTr("Show / hide done")],
                    ["7 7", qsTr("Delete task")],
                    ["2 / 8", qsTr("Page up / down")],
                    ["0", qsTr("Jump to top")],
                    ["*", qsTr("Sync now")],
                    ["9", qsTr("Account (on home)")],
                    ["", qsTr("Edit screen")],
                    ["↑ ↓", qsTr("Next / previous row")],
                    ["← →", qsTr("Change date, priority, list")],
                    ["OK", qsTr("Save (in title) / next")],
                    ["0 1 2 7", qsTr("Due: none, today, tomorrow, +week")],
                    ["Back", qsTr("Leave; typed text is kept")]
                ]
                Item {
                    width: col.width
                    height: modelData[0] === "" ? sect.height : Math.max(keyLabel.height, desc.height) + Theme.paddingSmall
                    SectionHeader { id: sect; visible: modelData[0] === ""; text: modelData[1] }
                    Label {
                        id: keyLabel
                        visible: modelData[0] !== ""
                        x: Theme.horizontalPageMargin
                        width: Theme.itemSizeExtraLarge
                        text: modelData[0]
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Label {
                        id: desc
                        visible: modelData[0] !== ""
                        anchors { left: keyLabel.right; right: parent.right; rightMargin: Theme.horizontalPageMargin }
                        text: modelData[1]
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
            }

            SectionHeader { text: qsTr("Sync") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("Tasks8020 connects either with the CalDAV account from Settings → Accounts or with a "
                           + "Nextcloud login typed in the app; choose on the Account screen (9), and log out "
                           + "there to switch. It talks to the server "
                           + "itself, because Sailfish's own calendar sync only downloads events, not tasks. "
                           + "Changes are saved on the phone straight away and uploaded a few seconds later; "
                           + "with no signal they wait for the next sync. If a task was also changed on the server "
                           + "in the meantime, the server's version wins. New tasks from other devices come in "
                           + "when the app starts or comes back to the front; to fetch them now, choose "
                           + "Sync now on the main screen or press * anywhere.")
            }
        }
        VerticalScrollDecorator { flickable: flick }
    }
}
