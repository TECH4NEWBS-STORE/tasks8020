import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

CoverBackground {
    id: cover
    property var next: []
    property int open: 0
    property int dueNow: 0

    function refresh() {
        var t = Store.tasks("", false)
        open = t.length
        var n = 0
        for (var i = 0; i < t.length; i++) if (t[i].due && t[i].dueDays <= 0) n++
        dueNow = n
        next = t.slice(0, 4)
    }
    Connections { target: Store; onChanged: cover.refresh(); onListsChanged: cover.refresh() }
    Component.onCompleted: refresh()

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.paddingLarge }
        spacing: Theme.paddingSmall

        Row {
            spacing: Theme.paddingMedium
            Label { text: String(cover.open); font.pixelSize: Theme.fontSizeHuge; color: Theme.primaryColor }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label { text: qsTr("open"); font.pixelSize: Theme.fontSizeSmall; color: Theme.secondaryColor }
                Label {
                    visible: cover.dueNow > 0
                    text: qsTr("%1 due").arg(cover.dueNow)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                }
            }
        }
        Repeater {
            model: cover.next
            Label {
                width: cover.width - 2 * Theme.paddingLarge
                text: modelData.summary
                font.pixelSize: Theme.fontSizeExtraSmall
                truncationMode: TruncationMode.Fade
            }
        }
    }
    CoverPlaceholder {
        visible: !Store.configured
        text: "Tasks8020"
        icon.source: "/usr/share/icons/hicolor/86x86/apps/harbour-tasks8020.png"
    }

    CoverActionList {
        enabled: Store.configured
        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: Store.requestNewTask("")
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-sync"
            onTriggered: Store.sync()
        }
    }
}
