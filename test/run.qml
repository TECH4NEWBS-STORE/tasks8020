import QtQuick 2.0
import QtQuick.Window 2.2
import QtTest 1.0
import "app/components"

Item {
    id: root
    width: 480; height: 640

    Loader { id: appLoader; anchors.fill: parent; active: false; source: "app/harbour-tasks8020.qml" }
    Row {
        id: coverRow
        visible: false
        Loader { id: coverLoader; active: false; width: 234; height: 374; source: "app/cover/CoverPage.qml" }
    }

    TestCase {
        id: tc
        name: "flow"
        when: windowShown
        property int shot: 0
        property int failures: 0
        property int sysBack: 0
        function snap(name, item) {
            wait(350)
            var done = false
            ;(item || root).grabToImage(function (r) { r.saveToFile("/out/" + (++tc.shot < 10 ? "0" : "") + tc.shot + "-" + name + ".png"); done = true })
            waitFor(function () { return done }, 5000)
        }
        function waitFor(fn, ms) { var t = 0; while (!fn() && t < ms) { wait(50); t += 50 } return fn() }
        function ps() { return appLoader.item.pageStack }
        function cur() { return ps().currentPage }
        function check(cond, msg) { console.warn((cond ? "### PASS " : "### FAIL ") + msg); if (!cond) failures++ }
        function settle() { wait(260); waitFor(function () { return !ps().busy }, 2000); wait(250) }

        // Same rules as src/keyrouter.cpp: while a text box has focus only navigation /
        // confirm / back keys go to the app, the rest type into the box.
        function inText() {
            var f = root.Window.activeFocusItem
            var s = String(f)
            return f !== null && (s.indexOf("QQuickTextInput") === 0 || s.indexOf("QQuickTextEdit") === 0)
        }
        function route(k) {
            var t = inText()
            if (t && [Qt.Key_Up, Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Select, Qt.Key_Back, Qt.Key_Escape].indexOf(k) < 0) {
                keyClick(k); return
            }
            if (KeyRouter.backToSystem && !t && [Qt.Key_Back, Qt.Key_Escape, Qt.Key_Backspace].indexOf(k) >= 0) { sysBack++; return }
            KeyRouter.key(k, true, false, t)
            KeyRouter.key(k, false, false, t)
        }
        function key(k, n) { for (var i = 0; i < (n || 1); i++) { route(k); wait(40) } }
        function type(s) { for (var i = 0; i < s.length; i++) { keyClick(s.charAt(i)); wait(10) } }
        function back() { key(Qt.Key_Escape); settle() }

        function test_flow() {
            Store._sfAccounts = []
            Store._sfWorks = false
            appLoader.active = true
            waitFor(function () { return appLoader.status === Loader.Ready && ps().depth >= 1 }, 5000)
            wait(800); settle()
            check(ps().depth === 2 && !Store.configured, "first start: account screen opens, nothing connected yet")
            check(cur().choosing, "first start asks how to connect")
            snap("account-choose")

            // Sailfish account chosen, none visible yet: report + Check again
            key(Qt.Key_Return); settle()
            check(cur().mode === "sailfish" && cur().sfReport.indexOf("Accounts the app can see: 0") >= 0,
                  "no Sailfish account: shows what the app can see")
            snap("account-sf-none")
            Store._sfAccounts = [{ id: 7, name: "Nextcloud", provider: "nextcloud", server: "https://cloud.example.com", enabled: true }]
            key(Qt.Key_Return); settle()
            check(cur().sfAccounts.length === 1, "Check again finds the account")

            // ...but Sailfish refuses the password
            key(Qt.Key_Return); wait(800)
            check(!Store.configured, "refused Sailfish login stays on account screen")
            snap("account-sf-refused")
            back()
            check(ps().depth === 2 && cur().choosing, "Back returns to the choice")

            // Nextcloud login with the D-pad + keypad only
            key(Qt.Key_Down); key(Qt.Key_Return); settle()
            check(cur().mode === "manual" && inText(), "Nextcloud login opens with the server box focused")
            type("cloud.example.com"); key(Qt.Key_Return)
            type("demo"); key(Qt.Key_Down)
            type("wrong"); key(Qt.Key_Return); wait(900)
            check(!Store.configured, "wrong password stays on account screen")
            snap("login-error")
            for (var z = 0; z < 5; z++) keyClick(Qt.Key_Backspace)
            type("right"); key(Qt.Key_Return); wait(800)
            check(Store.configured && Store.accountSource === "manual", "logged in by hand")
            wait(900); settle()
            check(ps().depth === 1, "back on home after login")
            snap("lists")

            // log out, then connect the other way: 9, Up to Log out, OK OK, OK Sailfish, OK account
            Store._sfWorks = true
            key(Qt.Key_9); settle()
            check(ps().depth === 2, "9 opens account")
            snap("account")
            key(Qt.Key_Up, 15); key(Qt.Key_Return); wait(200)
            check(Store.configured, "first OK on Log out only asks to confirm")
            snap("logout-armed")
            key(Qt.Key_Return); settle()
            check(!Store.configured && cur().choosing, "second OK logs out and shows the choice")
            snap("logged-out")
            key(Qt.Key_Return); settle()
            key(Qt.Key_Return); wait(800)
            check(Store.accountSource === "sailfish", "OK on the Sailfish account signs in with it")
            wait(900); settle()
            check(ps().depth === 1, "account screen closes after sign-in")

            // Sync row (rows: new, sync, today, all, Personal...)
            wait(1700); settle()
            key(Qt.Key_0); key(Qt.Key_Down); key(Qt.Key_Return); wait(100)
            check(Store.syncing && ps().depth === 1, "OK on Sync now syncs and stays on home")
            snap("home-syncing")
            wait(1700); settle()

            // open Groceries, tick everything: "All done" shows, but not over the open Done section
            key(Qt.Key_0); key(Qt.Key_Down, 6); key(Qt.Key_Return); settle()
            check(cur().title === "Groceries", "opened Groceries")
            if (cur().showDone) { key(Qt.Key_3); settle() }
            for (var g = 0; g < 10 && cur().openCount > 0; g++) { key(Qt.Key_0); key(Qt.Key_Down); key(Qt.Key_Return); wait(700); settle() }
            check(cur().openCount === 0 && cur().allDoneShown, "All done shows when everything is ticked")
            key(Qt.Key_3); settle()
            check(cur().showDone && !cur().allDoneShown, "All done hidden while Done is expanded")
            snap("all-done-expanded")
            key(Qt.Key_3); settle()
            key(Qt.Key_Left); settle()

            // open Personal
            key(Qt.Key_0); key(Qt.Key_Down, 4); key(Qt.Key_Return); settle()
            check(ps().depth === 2, "opened a list")
            snap("personal")
            var before = Store.tasks("nc-personal", false).length
            key(Qt.Key_Return); wait(700); settle()
            check(Store.tasks("nc-personal", false).length === before - 1, "OK ticks off a task (" + before + " -> " + Store.tasks("nc-personal", false).length + ")")
            key(Qt.Key_3); settle()
            snap("show-done")
            key(Qt.Key_3); settle()

            // new task with keypad only
            key(Qt.Key_1); settle()
            check(ps().depth === 3, "1 opens new task")
            check(inText(), "title box has the keypad")
            type("Buy AA batteries")
            key(Qt.Key_Down)
            check(!inText(), "Down leaves the title box")
            key(Qt.Key_Right, 2)                            // due tomorrow
            key(Qt.Key_Down); key(Qt.Key_Right, 3)          // high priority
            snap("new-task")
            key(Qt.Key_Down)                                // list
            key(Qt.Key_Down)                                // notes
            check(inText(), "notes box has the keypad")
            type("AA x4")
            key(Qt.Key_Down)                                // save
            snap("new-task-save")
            key(Qt.Key_Return); settle()
            var found = false, tk = Store.tasks("nc-personal", false)
            for (var i = 0; i < tk.length; i++) if (tk[i].summary === "Buy AA batteries" && tk[i].dueDays === 1 && tk[i].priority === 1 && tk[i].notes === "AA x4") found = true
            check(found, "new task saved with due tomorrow, high priority, notes")
            check(ps().depth === 2, "back on list after save")
            snap("after-add")

            // quick add: 1, type, OK
            key(Qt.Key_1); settle(); type("Quick one"); key(Qt.Key_Return); settle()
            check(Store.tasks("nc-personal", false).some(function (t) { return t.summary === "Quick one" }), "quick add with OK in title")

            // edit an existing task: rename it, Back keeps the change
            key(Qt.Key_0); key(Qt.Key_Down, 2); key(Qt.Key_Right); settle()
            check(ps().depth === 3, "Right opens editor")
            var uid = cur().taskUid
            snap("edit")
            key(Qt.Key_Up, 10)
            check(inText(), "Up reaches the title box")
            type(" now")
            back()
            check(ps().depth === 2 && Store.task(uid).summary.indexOf(" now") > 0, "Back from editor keeps the typed change")

            // delete with 7 7
            var n0 = Store.tasks("nc-personal", false).length
            key(Qt.Key_0); key(Qt.Key_Down); key(Qt.Key_7); snap("delete-armed"); key(Qt.Key_7); settle()
            check(Store.tasks("nc-personal", false).length === n0 - 1, "7 7 deletes")

            key(Qt.Key_NumberSign); settle(); snap("help")
            key(Qt.Key_Left); settle()
            check(ps().depth === 2, "Left closes help")
            key(Qt.Key_Left); settle()
            check(ps().depth === 1, "Left goes back to lists")
            key(Qt.Key_Down); key(Qt.Key_Return); settle(); snap("today")
            back()
            check(ps().depth === 1, "Back key goes back")
            check(sysBack === 0, "Back on sub-pages never reached the system (" + sysBack + ")")
            back()
            check(sysBack === 1 && ps().depth === 1, "Back on home is left to the system")
            key(Qt.Key_Down); key(Qt.Key_Return); settle(); snap("all")
            back()

            // key tester: account → Up twice from "Back to tasks" → OK
            key(Qt.Key_9); settle()
            key(Qt.Key_Up, 2); key(Qt.Key_Return); settle()
            check(ps().depth === 3, "key tester opens")
            snap("keytester")
            back()
            check(ps().depth === 3, "one Back stays in key tester")
            back()
            check(ps().depth === 2, "second Back leaves key tester")
            back()

            coverLoader.active = true; coverRow.visible = true; wait(300)
            snap("cover", coverLoader)
            console.warn("### FAILURES " + failures)
        }
    }
}
