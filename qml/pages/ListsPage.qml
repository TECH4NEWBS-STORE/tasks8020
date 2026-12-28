import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Util.js" as Util

// Home: New task, Today, All tasks, every task list, Account.
Page {
    id: page
    readonly property bool isHome: true     // Back closes the app here
    property bool started: false

    // Holds the focus, so the Back key reaches Sailfish through this page.
    Item { id: keyCatcher; focus: true }

    ListModel { id: rows }

    function rebuild() {
        var keepKey = list.currentIndex >= 0 && list.currentIndex < rows.count ? rows.get(list.currentIndex).key : ""
        rows.clear()
        var all = Store.tasks("", false)
        var late = 0
        for (var i = 0; i < all.length; i++) if (all[i].due && all[i].dueDays <= 0) late++
        rows.append({ key: "new", kind: "new", name: qsTr("New task"), color: "", count: -1, sub: "" })
        rows.append({ key: "sync", kind: "sync", name: qsTr("Sync now"), color: "", count: -1, sub: "-" })
        rows.append({ key: "today", kind: "today", name: qsTr("Today"), color: "", count: late, sub: qsTr("Due and overdue") })
        rows.append({ key: "all", kind: "all", name: qsTr("All tasks"), color: "", count: all.length, sub: "" })
        var lists = Store.lists
        for (var j = 0; j < lists.length; j++) {
            var l = lists[j]
            rows.append({ key: l.uid, kind: "list", name: l.name, color: String(l.color), count: l.openCount,
                          sub: l.readOnly ? qsTr("Read only") : "" })
        }
        rows.append({ key: "account", kind: "account", name: qsTr("Account"), color: "", count: -1,
                     sub: Store.configured ? Store.accountLabel : qsTr("Not connected") })
        for (var k = 0; k < rows.count; k++) if (rows.get(k).key === keepKey) { list.currentIndex = k; return }
        if (list.currentIndex >= rows.count) list.currentIndex = rows.count - 1
    }

    function openAccount(immediate) {
        pageStack.push(Qt.resolvedUrl("AccountPage.qml"), {},
                       immediate ? PageStackAction.Immediate : PageStackAction.Animated)
    }
    function open(i, immediate) {
        if (i < 0 || i >= rows.count) return
        var r = rows.get(i)
        if (r.kind === "account") { openAccount(); return }
        if (!Store.configured) { openAccount(); return }
        if (r.kind === "new") { Store.requestNewTask(""); return }
        if (r.kind === "sync") { Store.sync(); return }
        Store.setSetting("lastList", r.key)
        pageStack.push(Qt.resolvedUrl("TasksPage.qml"),
                       { mode: r.kind, listUid: r.kind === "list" ? r.key : "", title: r.name },
                       immediate ? PageStackAction.Immediate : PageStackAction.Animated)
    }

    function handleKey(k, pressed, autoRepeat, inText) {
        if (!pressed) return
        if (list.handleKey(k, autoRepeat)) return
        if (autoRepeat) return
        if (Util.isOk(k) || k === Qt.Key_Right) open(list.currentIndex)
        else if (k === Qt.Key_1) open(0)
        else if (k === Qt.Key_9) openAccount()
        else if (k === Qt.Key_Asterisk) Store.sync()
        else if (k === Qt.Key_NumberSign) pageStack.push(Qt.resolvedUrl("HelpPage.qml"))
    }

    Connections {
        target: Store
        onChanged: page.rebuild()
        onListsChanged: page.rebuild()
        onAccountChanged: page.rebuild()
        onLoginFinished: {
            // Automatic sign-in with the Sailfish account failed: show the account screen.
            if (!ok && !Store.configured && pageStack.currentPage === page) page.openAccount()
        }
    }
    Component.onCompleted: rebuild()

    onStatusChanged: {
        if (status !== PageStatus.Active) return
        keyCatcher.forceActiveFocus()
        if (started) return
        started = true
        if (!Store.configured) {
            // First start or logged out: let the user choose how to connect.
            accountTimer.start()
        } else {
            // Jump straight back into the list used last time.
            var last = Store.setting("lastList", "")
            for (var i = 0; i < rows.count; i++) {
                var kd = rows.get(i).kind
                if (rows.get(i).key === last && kd !== "new" && kd !== "account" && kd !== "sync") {
                    list.currentIndex = i
                    restoreTimer.start()
                    break
                }
            }
        }
    }
    Timer { id: accountTimer; interval: 1; onTriggered: page.openAccount(true) }
    Timer { id: restoreTimer; interval: 1; onTriggered: page.open(list.currentIndex, true) }

    CompactHeader {
        id: header
        title: "Tasks"
        description: Store.syncing ? (Store.status || qsTr("Syncing…"))
                     : Store.pendingChanges > 0 ? qsTr("%n change(s) to upload", "", Store.pendingChanges)
                     : Store.configured ? Store.accountLabel : qsTr("Not connected")
        busy: Store.syncing
    }

    NavList {
        id: list
        anchors { top: header.bottom; bottom: hints.top; left: parent.left; right: parent.right }
        model: rows

        PullDownMenu {
            MenuItem { text: qsTr("Help"); onClicked: pageStack.push(Qt.resolvedUrl("HelpPage.qml")) }
            MenuItem { text: qsTr("Account"); onClicked: page.openAccount() }
            MenuItem { text: qsTr("Sync now"); enabled: Store.configured; onClicked: Store.sync() }
        }

        delegate: BackgroundItem {
            id: row
            width: list.width
            height: Theme.itemSizeSmall + (subLbl.visible ? subLbl.height / 2 : 0)
            highlighted: down
            readonly property bool current: ListView.isCurrentItem
            onClicked: { list.currentIndex = index; page.open(index) }

            Rectangle {
                width: Theme.paddingSmall; height: parent.height
                color: Theme.highlightColor
                visible: row.current
            }
            Item {
                id: marker
                width: Theme.iconSizeMedium; height: width
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin - Theme.paddingSmall; verticalCenter: parent.verticalCenter }
                Rectangle {
                    visible: model.kind === "list"
                    anchors.centerIn: parent
                    width: Theme.iconSizeSmall * 0.8; height: width; radius: width / 2
                    color: model.color || Theme.secondaryColor
                }
                Image {
                    visible: model.kind !== "list"
                    anchors.centerIn: parent
                    source: {
                        var c = row.current || row.highlighted ? Theme.highlightColor : Theme.primaryColor
                        var n = model.kind === "new" ? "icon-m-add"
                              : model.kind === "today" ? "icon-m-date"
                              : model.kind === "account" ? "icon-m-person"
                              : model.kind === "sync" ? "icon-m-sync"
                              : "icon-m-note"
                        return "image://theme/" + n + "?" + c
                    }
                }
            }
            Column {
                anchors { left: marker.right; leftMargin: Theme.paddingMedium; right: countLbl.left; rightMargin: Theme.paddingMedium
                          verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    text: model.kind === "sync" && Store.syncing ? qsTr("Syncing…") : model.name
                    color: row.current || row.highlighted ? Theme.highlightColor : Theme.primaryColor
                    font.bold: row.current
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    id: subLbl
                    width: parent.width
                    visible: model.sub.length > 0
                    text: model.kind === "sync" ? (Store.syncing ? qsTr("Getting tasks from the server")
                                                   : (Store.status || qsTr("Get new and changed tasks")))
                                                : model.sub
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.current || row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
            }
            Label {
                id: countLbl
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: model.count > 0 ? String(model.count) : ""
                color: model.kind === "today" && model.count > 0 ? Theme.highlightColor
                       : (row.current ? Theme.highlightColor : Theme.secondaryColor)
            }
        }

        ViewPlaceholder {
            enabled: Store.configured && !Store.syncing && Store.lists.length === 0
            text: qsTr("No task lists")
            hintText: qsTr("Create a list in Nextcloud Tasks (or a calendar with tasks turned on), then press * to sync.")
        }
    }

    HintBar {
        id: hints
        anchors.bottom: parent.bottom
        status: Store.syncing ? "" : Store.status
        hint: qsTr("OK open · 1 new · * sync · # help")
    }
}
