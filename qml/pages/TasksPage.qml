import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Util.js" as Util

// One task list (or the Today / All views). OK ticks a task off, Right edits it.
Page {
    id: page

    property string mode: "list"      // "list", "all" or "today"
    property string listUid: ""
    property string title: ""
    property bool showDone: Store.setting("showDone", false) === true || Store.setting("showDone", false) === "true"
    property bool listReadOnly: false
    property bool _keepIndex: false
    property string _armedDelete: ""
    property int openCount: 0
    property int doneCount: 0
    // "All done" is hidden while the Done section is open, or it would sit on top of the done tasks.
    readonly property bool allDoneShown: openCount === 0 && Store.ready && !(showDone && doneCount > 0)

    ListModel { id: rows }

    function rebuild() {
        var keepKey = list.currentIndex >= 0 && list.currentIndex < rows.count ? rows.get(list.currentIndex).key : ""
        var keepIdx = list.currentIndex
        var tasks = Store.tasks(mode === "list" ? listUid : "", true)
        var open = [], done = []
        for (var i = 0; i < tasks.length; i++) {
            var t = tasks[i]
            if (mode === "today") {
                if (!t.done && !(t.due && t.dueDays <= 0)) continue
                if (t.done && (t.completedAt === 0 || new Date(t.completedAt).toDateString() !== new Date().toDateString())) continue
            }
            (t.done ? done : open).push(t)
        }
        listReadOnly = false
        if (mode === "list") {
            var ls = Store.lists
            for (var l = 0; l < ls.length; l++) if (ls[l].uid === listUid) { listReadOnly = ls[l].readOnly; title = ls[l].name }
        }
        rows.clear()
        if (!listReadOnly) rows.append(blank("new", "new"))
        for (var a = 0; a < open.length; a++) rows.append(fromTask(open[a]))
        if (done.length > 0) {
            var h = blank("doneHeader", "doneHeader"); h.count = done.length
            rows.append(h)
            if (showDone) for (var b = 0; b < done.length; b++) rows.append(fromTask(done[b]))
        }
        openCount = open.length
        doneCount = done.length
        var idx = -1
        if (_keepIndex) idx = Math.min(keepIdx, rows.count - 1)
        else for (var k = 0; k < rows.count; k++) if (rows.get(k).key === keepKey) { idx = k; break }
        _keepIndex = false
        if (idx < 0) idx = (!listReadOnly && open.length > 0) ? 1 : 0
        list.currentIndex = Math.max(0, idx)
    }
    function blank(key, kind) {
        return { key: key, kind: kind, summary: "", notes: "", done: false, due: "", priority: 0,
                 listName: "", listColor: "", recurs: false, readOnly: false, pending: false, count: 0 }
    }
    function fromTask(t) {
        return { key: t.uid, kind: "task", summary: t.summary || qsTr("(untitled)"), notes: t.notes,
                 done: t.done, due: t.due, priority: t.priority, listName: t.listName,
                 listColor: String(t.listColor), recurs: t.recurs, readOnly: t.readOnly, pending: false, count: 0 }
    }

    function toggle(i) {
        if (i < 0 || i >= rows.count) return
        var r = rows.get(i)
        if (r.kind === "new") { newTask(); return }
        if (r.kind === "doneHeader") { setShowDone(!showDone); return }
        if (r.readOnly) { flash(qsTr("This list is read only")); return }
        if (r.pending) return
        rows.setProperty(i, "pending", true)
        pendingTimer.uid = r.key
        pendingTimer.done = !r.done
        pendingTimer.restart()
    }
    // Short pause so the tick is visible before the task moves away.
    Timer {
        id: pendingTimer
        property string uid
        property bool done
        interval: 380
        onTriggered: {
            page._keepIndex = true
            if (!Store.setDone(uid, done)) page.rebuild()
        }
    }
    function newTask() { Store.requestNewTask(mode === "list" ? listUid : "") }
    function edit(i) {
        if (i < 0 || i >= rows.count) return
        var r = rows.get(i)
        if (r.kind !== "task") { toggle(i); return }
        pageStack.push(Qt.resolvedUrl("EditPage.qml"), { taskUid: r.key })
    }
    function remove(i) {
        if (i < 0 || i >= rows.count) return
        var r = rows.get(i)
        if (r.kind !== "task") return
        if (r.readOnly) { flash(qsTr("This list is read only")); return }
        if (_armedDelete !== r.key) {
            _armedDelete = r.key
            armTimer.restart()
            flash(qsTr("Press 7 again to delete"))
            return
        }
        _armedDelete = ""
        _keepIndex = true
        Store.removeTask(r.key)
        flash(qsTr("Deleted"))
    }
    Timer { id: armTimer; interval: 2500; onTriggered: page._armedDelete = "" }
    function setShowDone(v) {
        showDone = v
        Store.setSetting("showDone", v)
        rebuild()
    }

    property string flashText: ""
    function flash(t) { flashText = t; flashTimer.restart() }
    Timer { id: flashTimer; interval: 2500; onTriggered: page.flashText = "" }

    DeferredBack { id: back; page: page }

    function handleKey(k, pressed, autoRepeat, inText) {
        if (!pressed) {
            if (Util.isBack(k) && !autoRepeat) back.trigger()
            return
        }
        if (Util.isBack(k)) return
        if (list.handleKey(k, autoRepeat)) return
        if (autoRepeat) return
        if (Util.isOk(k) || k === Qt.Key_5) toggle(list.currentIndex)
        else if (k === Qt.Key_Right || k === Qt.Key_9) edit(list.currentIndex)
        else if (k === Qt.Key_Left) back.trigger()
        else if (k === Qt.Key_1) newTask()
        else if (k === Qt.Key_3) setShowDone(!showDone)
        else if (k === Qt.Key_7) remove(list.currentIndex)
        else if (k === Qt.Key_Asterisk) Store.sync()
        else if (k === Qt.Key_NumberSign) pageStack.push(Qt.resolvedUrl("HelpPage.qml"))
    }

    Connections { target: Store; onChanged: page.rebuild() }
    Component.onCompleted: rebuild()

    CompactHeader {
        id: header
        title: page.title
        description: Store.syncing ? qsTr("Syncing…") : qsTr("%n open", "", page.openCount)
        busy: Store.syncing
    }

    NavList {
        id: list
        anchors { top: header.bottom; bottom: hints.top; left: parent.left; right: parent.right }
        model: rows

        PullDownMenu {
            MenuItem { text: qsTr("Sync now"); onClicked: Store.sync() }
            MenuItem { text: page.showDone ? qsTr("Hide done") : qsTr("Show done"); onClicked: page.setShowDone(!page.showDone) }
            MenuItem { visible: !page.listReadOnly; text: qsTr("New task"); onClicked: page.newTask() }
        }

        delegate: ListItem {
            id: row
            width: list.width
            contentHeight: model.kind === "task" ? Math.max(Theme.itemSizeSmall, content.height + 2 * Theme.paddingSmall)
                                                 : Theme.itemSizeSmall
            readonly property bool current: ListView.isCurrentItem
            readonly property bool shownDone: model.pending ? !model.done : model.done
            readonly property bool hi: current || highlighted
            onClicked: { list.currentIndex = index; page.edit(index) }

            menu: model.kind === "task" && !model.readOnly ? taskMenu : null
            Component {
                id: taskMenu
                ContextMenu {
                    MenuItem { text: row.shownDone ? qsTr("Mark not done") : qsTr("Mark done"); onClicked: page.toggle(index) }
                    MenuItem { text: qsTr("Edit"); onClicked: page.edit(index) }
                    MenuItem {
                        text: qsTr("Delete")
                        onClicked: {
                            var uid = model.key
                            row.remorseAction(qsTr("Deleting"), function () { Store.removeTask(uid) })
                        }
                    }
                }
            }

            Rectangle {
                width: Theme.paddingSmall; height: parent.height
                color: Theme.highlightColor
                visible: row.current
            }

            // "Add task" and "Done (n)" rows
            Row {
                visible: model.kind !== "task"
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin - Theme.paddingSmall; verticalCenter: parent.verticalCenter }
                spacing: Theme.paddingMedium
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/" + (model.kind === "new" ? "icon-m-add"
                                               : page.showDone ? "icon-m-up" : "icon-m-down")
                            + "?" + (row.hi ? Theme.highlightColor : Theme.primaryColor)
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: model.kind === "new" ? qsTr("Add task") : qsTr("Done (%1)").arg(model.count)
                    color: row.hi ? Theme.highlightColor : (model.kind === "new" ? Theme.primaryColor : Theme.secondaryColor)
                    font.bold: row.current
                }
            }

            // A task: Sailfish switch as the tick box, title, then due / priority / list.
            Switch {
                id: box
                visible: model.kind === "task"
                anchors { left: parent.left; leftMargin: Theme.paddingSmall; verticalCenter: parent.verticalCenter }
                width: Theme.itemSizeExtraSmall; height: width
                automaticCheck: false
                checked: row.shownDone
                highlighted: row.hi
                onClicked: { list.currentIndex = index; page.toggle(index) }
            }
            Column {
                id: content
                visible: model.kind === "task"
                anchors { left: box.right; right: parent.right; rightMargin: Theme.horizontalPageMargin
                          verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    text: model.summary
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.strikeout: row.shownDone
                    font.bold: row.current
                    color: row.shownDone ? (row.hi ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                                         : (row.hi ? Theme.highlightColor : Theme.primaryColor)
                }
                Row {
                    spacing: Theme.paddingMedium
                    visible: (model.due !== "" && !model.done) || (model.priority > 0 && !model.done)
                             || model.recurs || page.mode !== "list" || model.notes !== ""
                    Label {
                        visible: model.due !== "" && !model.done
                        text: Util.dueLabel(model.due)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.bold: Util.daysFromToday(model.due) < 0
                        color: Util.daysFromToday(model.due) <= 0 ? Theme.highlightColor
                               : (row.hi ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                    }
                    Label {
                        visible: model.priority > 0 && !model.done
                        text: Util.priorityMarks(model.priority)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.bold: true
                        color: Theme.highlightColor
                    }
                    Image {
                        visible: model.recurs
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.iconSizeExtraSmall; height: width
                        source: "image://theme/icon-s-sync?" + (row.hi ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                    }
                    Label {
                        visible: model.notes !== ""
                        text: "…"
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: row.hi ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    }
                    Rectangle {
                        visible: page.mode !== "list"
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.paddingMedium; height: width; radius: width / 2
                        color: model.listColor || Theme.secondaryColor
                    }
                    Label {
                        visible: page.mode !== "list"
                        text: model.listName
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: row.hi ? Theme.secondaryHighlightColor : Theme.secondaryColor
                        truncationMode: TruncationMode.Fade
                        width: Math.min(implicitWidth, content.width * 0.5)
                    }
                }
            }
        }

        ViewPlaceholder {
            // Hidden while the Done section is open, or it would sit on top of the done tasks.
            enabled: page.openCount === 0 && Store.ready && !(page.showDone && page.doneCount > 0)
            text: qsTr("All done")
            hintText: page.listReadOnly ? "" : qsTr("Press 1 to add a task")
        }
    }

    HintBar {
        id: hints
        anchors.bottom: parent.bottom
        status: page.flashText || (Store.syncing ? "" : Store.status)
        hint: qsTr("OK done · → edit · 1 new · 3 done · 77 del · * sync")
    }
}
