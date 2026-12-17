pragma Singleton
import QtQuick 2.0

// In-memory stand-in for the C++ TaskStore, same QML API.
QtObject {
    id: s
    signal changed()
    signal syncFinished(bool ok, string message)
    signal newTaskRequested(string listUid)
    signal loginFinished(bool ok, string message)
    signal accountChanged()
    signal listsChanged2()
    property bool configured: false
    property int _sfId: 0
    property string accountSource: configured ? (_sfId > 0 ? "sailfish" : "manual") : ""
    property string accountLabel: configured ? (_sfId > 0 ? "Nextcloud (Sailfish account)" : userName + "@" + serverUrl.replace(/^https?:\/\//, "")) : ""
    // test knobs
    property var _sfAccounts: []
    property bool _sfWorks: true
    function sailfishAccounts() { return _sfAccounts }
    function sailfishAccountsReport() {
        return "Accounts database: not visible to the app\nAccounts the app can see: 0"
    }
    function useSailfishAccount(id) { sfTimer.id_ = id; sfTimer.start() }
    property Timer sfTimer: Timer {
        property int id_
        interval: 300
        onTriggered: {
            if (!s._sfWorks) { s.status = "Sailfish refused the saved login"; s.loginFinished(false, s.status); return }
            s._sfId = id_; s.serverUrl = "https://cloud.example.com"; s.userName = "demo"; s.configured = true
            s.status = "Found 3 task lists"; s.accountChanged(); s._commit(); s.loginFinished(true, s.status)
        }
    }
    property string serverUrl: ""
    property string userName: ""
    property bool insecure: false
    property int pendingChanges: 0
    property string _pendingUser
    function login(server, user, pass, insec) {
        _pendingUser = user
        loginTimer.ok = (pass === "right")
        loginTimer.server = server
        loginTimer.start()
    }
    property Timer loginTimer: Timer {
        property bool ok
        property string server
        interval: 600
        onTriggered: {
            if (ok) {
                s.configured = true; s.userName = s._pendingUser; s.serverUrl = "https://" + server
                s.accountChanged(); s.loginFinished(true, "Found 3 task lists"); s._commit()
            } else {
                s.loginFinished(false, "Wrong username or password (with 2FA use an app password)")
            }
        }
    }
    function logout() { _sfId = 0; configured = false; userName = ""; serverUrl = ""; accountChanged(); _commit() }
    property var lists: []
    property bool syncing: false
    property bool ready: true
    property string status: ""
    property int revision: 0
    property string defaultListUid: "nc-personal"
    property var _tasks: []
    property var _settings: ({})
    property int _n: 0

    function _iso(off) { var d = new Date(); d.setDate(d.getDate() + off); return Qt.formatDate(d, "yyyy-MM-dd") }
    function _days(iso) { if (!iso) return 0; var t = new Date(); t.setHours(0,0,0,0); var p = iso.split("-"); return Math.round((new Date(p[0], p[1]-1, p[2]) - t) / 86400000) }
    function _list(uid) { for (var i = 0; i < lists.length; i++) if (lists[i].uid === uid) return lists[i]; return null }
    function _rebuildLists() {
        var L = [
            { uid: "nc-personal", name: "Personal", color: "#e2231a", account: "3", readOnly: false, synced: true },
            { uid: "nc-work", name: "Work", color: "#0072bc", account: "3", readOnly: false, synced: true },
            { uid: "nc-groceries", name: "Groceries", color: "#3db54a", account: "3", readOnly: false, synced: true },
            { uid: "shared", name: "Team (shared)", color: "#ffd200", account: "3", readOnly: true, synced: true }
        ]
        for (var i = 0; i < L.length; i++) {
            var o = 0, d = 0
            for (var j = 0; j < _tasks.length; j++) if (_tasks[j].listUid === L[i].uid) { _tasks[j].done ? d++ : o++ }
            L[i].openCount = o; L[i].doneCount = d
        }
        lists = configured ? L : []
    }
    function _add(list, summary, dueOff, prio, done, notes, recurs) {
        _tasks.push({ uid: "t" + (++_n), listUid: list, summary: summary, due: dueOff === null ? "" : _iso(dueOff),
                      priority: prio, done: done, notes: notes || "", recurs: !!recurs, completedAt: done ? Date.now() - _n * 1000 : 0 })
    }
    Component.onCompleted: {
        _add("nc-personal", "Call mom back about the weekend", 0, 1, false)
        _add("nc-personal", "Renew car registration", -2, 5, false, "Need insurance card")
        _add("nc-personal", "Water the plants", 1, 0, false, "", true)
        _add("nc-personal", "Book dentist appointment", 6, 9, false)
        _add("nc-personal", "Return library books", null, 0, false)
        _add("nc-personal", "Back up the Commodore 64 floppies to SD2IEC", 12, 0, false)
        _add("nc-personal", "Pay electricity bill", null, 0, true)
        _add("nc-personal", "Pick up dry cleaning", null, 0, true)
        _add("nc-work", "Send invoice #2026-114", 0, 5, false)
        _add("nc-work", "Review Q1 roadmap", 3, 0, false)
        _add("nc-groceries", "Milk", null, 0, false)
        _add("nc-groceries", "Coffee beans", null, 0, false)
        _rebuildLists()
    }
    function _map(t) {
        var l = _list(t.listUid)
        return { uid: t.uid, summary: t.summary, notes: t.notes, done: t.done, priority: t.priority, recurs: t.recurs,
                 listUid: t.listUid, due: t.due, dueDays: _days(t.due), completedAt: t.completedAt,
                 listName: l ? l.name : "", listColor: l ? l.color : "#7869c4", readOnly: l ? l.readOnly : false }
    }
    function tasks(listUid, includeDone) {
        var open = [], done = []
        if (!configured) return []
        for (var i = 0; i < _tasks.length; i++) {
            var t = _tasks[i]
            if (listUid && t.listUid !== listUid) continue
            if (t.done) { if (includeDone) done.push(_map(t)) } else open.push(_map(t))
        }
        open.sort(function (a, b) {
            if (!!a.due !== !!b.due) return a.due ? -1 : 1
            if (a.due !== b.due) return a.due < b.due ? -1 : 1
            var pa = a.priority || 10, pb = b.priority || 10
            if (pa !== pb) return pa - pb
            return a.summary.localeCompare(b.summary)
        })
        done.sort(function (a, b) { return b.completedAt - a.completedAt })
        return open.concat(done)
    }
    function task(uid) { for (var i = 0; i < _tasks.length; i++) if (_tasks[i].uid === uid) return _map(_tasks[i]); return {} }
    function openCount(l) { return tasks(l, false).length }
    function _commit() { _rebuildLists(); revision++; changed() }
    function addTask(listUid, summary, due, priority, notes) {
        _tasks.push({ uid: "t" + (++_n), listUid: listUid || defaultListUid, summary: summary, due: due, priority: priority,
                      done: false, notes: notes, recurs: false, completedAt: 0 })
        _commit(); return "t" + _n
    }
    function updateTask(uid, summary, due, priority, notes) {
        for (var i = 0; i < _tasks.length; i++) if (_tasks[i].uid === uid) {
            _tasks[i].summary = summary; _tasks[i].due = due; _tasks[i].priority = priority; _tasks[i].notes = notes
        }
        _commit(); return true
    }
    function moveTask(uid, listUid) { for (var i = 0; i < _tasks.length; i++) if (_tasks[i].uid === uid) _tasks[i].listUid = listUid; _commit(); return true }
    function setDone(uid, d) {
        for (var i = 0; i < _tasks.length; i++) if (_tasks[i].uid === uid) { _tasks[i].done = d; _tasks[i].completedAt = d ? Date.now() : 0 }
        _commit(); return true
    }
    function removeTask(uid) { for (var i = 0; i < _tasks.length; i++) if (_tasks[i].uid === uid) _tasks.splice(i, 1); _commit(); return true }
    function sync() { syncing = true; syncTimer.start() }
    property Timer syncTimer: Timer { interval: 1500; onTriggered: { s.syncing = false; s.status = "Synced 12:00" } }
    function reload() { _commit() }
    function setting(k, f) { return _settings[k] !== undefined ? _settings[k] : f }
    function setSetting(k, v) { _settings[k] = v }
    function requestNewTask(l) { newTaskRequested(l) }
}
