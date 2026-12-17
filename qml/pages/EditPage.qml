import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Util.js" as Util

// New / edit task. Up/Down moves between rows, Left/Right changes a value,
// OK in the title saves straight away (quick add). Leaving with Back keeps a typed task.
Page {
    id: page

    property string taskUid: ""       // empty = new task
    property string listUid: ""       // preferred list for a new task
    readonly property bool isNew: taskUid === ""

    property string due: ""
    property int priority: 0
    property string targetList: ""
    property var writableLists: []
    property bool finished: false
    property bool armedDelete: false
    property string original: ""

    function snapshot() { return [titleField.text, due, priority, targetList, notesField.text].join("\u0001") }

    Component.onCompleted: {
        var ls = Store.lists, w = []
        for (var i = 0; i < ls.length; i++) if (!ls[i].readOnly) w.push(ls[i])
        writableLists = w
        if (isNew) {
            targetList = listUid !== "" ? listUid : Store.defaultListUid
        } else {
            var t = Store.task(taskUid)
            titleField.text = t.summary || ""
            notesField.text = t.notes || ""
            due = t.due || ""
            priority = t.priority || 0
            targetList = t.listUid || ""
        }
        original = snapshot()
    }

    property bool _focused: false
    onStatusChanged: {
        if (status === PageStatus.Active && !_focused) {
            _focused = true
            if (isNew) nav.first()
            else nav.select(saveRow)
        }
        // Back gesture / Back key: keep what was typed.
        if (status === PageStatus.Deactivating && !finished) {
            finished = true
            if (snapshot() !== original && titleField.text.trim() !== "") save(false)
        }
    }

    function listName(uid) {
        var ls = Store.lists
        for (var j = 0; j < ls.length; j++) if (ls[j].uid === uid) return ls[j].name
        return qsTr("(none)")
    }

    function stepDue(d) {
        if (due === "") { if (d > 0) due = Util.isoDate(new Date()); return }
        if (d < 0 && Util.daysFromToday(due) <= 0) { due = ""; return }
        var dt = Util.parseIso(due)
        dt.setDate(dt.getDate() + d)
        due = Util.isoDate(dt)
    }
    readonly property var prioSteps: [0, 9, 5, 1]
    function stepPriority(d) {
        var i = 0
        if (priority >= 1 && priority <= 4) i = 3
        else if (priority === 5) i = 2
        else if (priority >= 6) i = 1
        priority = prioSteps[Math.max(0, Math.min(prioSteps.length - 1, i + d))]
    }
    function stepList(d) {
        if (writableLists.length === 0) return
        var i = 0
        for (var k = 0; k < writableLists.length; k++) if (writableLists[k].uid === targetList) i = k
        i = (i + d + writableLists.length) % writableLists.length
        targetList = writableLists[i].uid
    }

    function save(pop) {
        var title = titleField.text.trim()
        if (title === "") { flash(qsTr("Type a title first")); nav.select(titleField); return }
        finished = true
        if (isNew) {
            var uid = Store.addTask(targetList, title, due, priority, notesField.text)
            if (uid !== "") Store.setSetting("defaultList", targetList)
        } else {
            Store.updateTask(taskUid, title, due, priority, notesField.text)
            var t = Store.task(taskUid)
            if (t.listUid && targetList && t.listUid !== targetList) Store.moveTask(taskUid, targetList)
        }
        if (pop) pageStack.pop()
    }
    function cancel() { finished = true; pageStack.pop() }
    function removeTask() {
        if (!armedDelete) { armedDelete = true; flash(qsTr("Press OK again to delete")); return }
        finished = true
        Store.removeTask(taskUid)
        pageStack.pop()
    }

    property string flashText: ""
    function flash(t) { flashText = t; flashTimer.restart() }
    Timer { id: flashTimer; interval: 2500; onTriggered: { page.flashText = ""; page.armedDelete = false } }

    DeferredBack { id: back; page: page }

    function handleKey(k, pressed, autoRepeat, inText) {
        if (!pressed) {
            if (Util.isBack(k) && !autoRepeat && !(inText && k === Qt.Key_Backspace)) back.trigger()
            return
        }
        var c = nav.current
        if (k === Qt.Key_Down) { nav.go(1); armedDelete = false; return }
        if (k === Qt.Key_Up) { nav.go(-1); armedDelete = false; return }
        if (Util.isBack(k) || autoRepeat && !(k === Qt.Key_Left || k === Qt.Key_Right)) return

        if (Util.isOk(k) && (c === titleField || c === saveRow)) { save(true); return }
        if (Util.isOk(k) && c === deleteRow) { removeTask(); return }
        if (Util.isOk(k) && c === notesField) { nav.select(saveRow); return }

        var d = k === Qt.Key_Right ? 1 : k === Qt.Key_Left ? -1 : 0
        if (c === dueRow) {
            if (d !== 0) stepDue(d)
            else if (k === Qt.Key_0) due = ""
            else if (k === Qt.Key_1) due = Util.isoDate(new Date())
            else if (k === Qt.Key_2) { due = Util.isoDate(new Date()); stepDue(1) }
            else if (k === Qt.Key_7) { if (due === "") due = Util.isoDate(new Date()); stepDue(7) }
            else if (Util.isOk(k)) nav.go(1)
        } else if (c === prioRow) {
            if (d !== 0) stepPriority(d)
            else if (k >= Qt.Key_0 && k <= Qt.Key_3) priority = [0, 9, 5, 1][k - Qt.Key_0]
            else if (Util.isOk(k)) nav.go(1)
        } else if (c === listRow) {
            if (d !== 0) stepList(d)
            else if (Util.isOk(k)) nav.go(1)
        } else if (k === Qt.Key_Left && !inText) {
            back.trigger()
        }
    }

    CompactHeader {
        id: header
        title: page.isNew ? qsTr("New task") : qsTr("Edit task")
        description: page.listName(page.targetList)
    }

    SilicaFlickable {
        id: flick
        anchors { top: header.bottom; bottom: hints.top; left: parent.left; right: parent.right }
        contentHeight: form.height + Theme.paddingLarge
        clip: true
        Behavior on contentY { NumberAnimation { duration: 80 } }

        FormNav {
            id: nav
            flickable: flick
            items: [titleField, dueRow, prioRow, listRow, notesField, saveRow, deleteRow]
        }

        Column {
            id: form
            width: parent.width
            y: Theme.paddingSmall

            TextField {
                id: titleField
                width: parent.width
                label: qsTr("Title")
                placeholderText: qsTr("What needs doing?")
                inputMethodHints: Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.save(true)
                onActiveFocusChanged: if (activeFocus) nav.select(titleField)
            }
            KeyRow {
                id: dueRow
                text: qsTr("Due")
                value: Util.longDate(page.due)
                stepper: true
                current: nav.current === dueRow
                description: current ? qsTr("0 none · 1 today · 2 tomorrow · 7 +week") : ""
                onClicked: nav.select(dueRow)
                onStepLeft: { nav.select(dueRow); page.stepDue(-1) }
                onStepRight: { nav.select(dueRow); page.stepDue(1) }
            }
            KeyRow {
                id: prioRow
                text: qsTr("Priority")
                value: Util.priorityName(page.priority) + (page.priority ? " " + Util.priorityMarks(page.priority) : "")
                stepper: true
                current: nav.current === prioRow
                onClicked: nav.select(prioRow)
                onStepLeft: { nav.select(prioRow); page.stepPriority(-1) }
                onStepRight: { nav.select(prioRow); page.stepPriority(1) }
            }
            KeyRow {
                id: listRow
                visible: page.writableLists.length > 1 || !page.isNew
                text: qsTr("List")
                value: page.listName(page.targetList)
                stepper: page.writableLists.length > 1
                current: nav.current === listRow
                onClicked: nav.select(listRow)
                onStepLeft: { nav.select(listRow); page.stepList(-1) }
                onStepRight: { nav.select(listRow); page.stepList(1) }
            }
            TextArea {
                id: notesField
                width: parent.width
                label: qsTr("Notes")
                placeholderText: qsTr("Notes (optional)")
                onActiveFocusChanged: if (activeFocus) nav.select(notesField)
            }
            KeyRow {
                id: saveRow
                button: true
                text: page.isNew ? qsTr("Save task") : qsTr("Save changes")
                current: nav.current === saveRow
                onClicked: { nav.select(saveRow); page.save(true) }
            }
            KeyRow {
                id: deleteRow
                visible: !page.isNew
                button: true
                accent: page.armedDelete ? "#ff4d4d" : Theme.secondaryHighlightColor
                text: page.armedDelete ? qsTr("Press OK again to delete") : qsTr("Delete task")
                current: nav.current === deleteRow
                onClicked: { nav.select(deleteRow); page.removeTask() }
            }
        }
        VerticalScrollDecorator { flickable: flick }
    }

    HintBar {
        id: hints
        anchors.bottom: parent.bottom
        status: page.flashText
        hint: nav.current === titleField ? qsTr("Type the title · OK save · ↓ more")
              : nav.current === notesField ? qsTr("Type notes · ↑↓ move · OK next")
              : (nav.current === saveRow || nav.current === deleteRow) ? qsTr("OK select · ↑↓ move · ← cancel")
              : qsTr("← → change · ↑↓ move · OK next")
    }
}
