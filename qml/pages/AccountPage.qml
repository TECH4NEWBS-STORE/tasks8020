import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../components/Util.js" as Util

// Not connected: choose how to connect — the CalDAV account from Settings → Accounts,
// or a Nextcloud login typed in here. Connected: shows how, and offers Log out, after
// which the choice comes back.
Page {
    id: page

    property var sfAccounts: []
    property bool insecure: Store.insecure
    property bool working: false
    property string message: ""
    property bool _focused: false
    // "" = choosing, "sailfish" = picking a Settings → Accounts account, "manual" = Nextcloud form
    property string mode: ""
    property bool logoutArmed: false

    readonly property bool choosing: !Store.configured && mode === ""

    property string sfReport: ""
    function refreshAccounts() {
        sfAccounts = Store.sailfishAccounts()
        sfReport = sfAccounts.length === 0 ? Store.sailfishAccountsReport() : ""
    }
    Component.onCompleted: refreshAccounts()

    onStatusChanged: {
        if (status === PageStatus.Active && !_focused) {
            _focused = true
            if (Store.configured) nav.select(doneRow)
            else nav.select(chooseSailfishRow)
        }
    }

    function setMode(m) {
        if (working) return
        var from = mode
        mode = m
        message = ""
        flick.contentY = 0
        if (m === "sailfish") {
            refreshAccounts()
            focusTimer.target = sfAccounts.length > 0 ? "account" : "recheck"
        } else if (m === "manual") {
            focusTimer.target = "server"
        } else {
            focusTimer.target = from === "manual" ? "chooseManual" : "chooseSailfish"
        }
        focusTimer.start()
    }
    // Wait a tick so the rows of the new mode are visible before moving to them.
    Timer {
        id: focusTimer
        property string target
        interval: 1
        onTriggered: {
            if (target === "account" && accRepeater.itemAt(0)) nav.select(accRepeater.itemAt(0))
            else if (target === "recheck") nav.select(recheckRow)
            else if (target === "server") nav.select(serverField)
            else if (target === "chooseManual") nav.select(chooseManualRow)
            else nav.select(chooseSailfishRow)
        }
    }

    function recheck() {
        refreshAccounts()
        message = sfAccounts.length > 0 ? qsTr("Found %n account(s)", "", sfAccounts.length) : qsTr("Still none found")
        if (sfAccounts.length > 0) { focusTimer.target = "account"; focusTimer.start() }
    }
    function useSailfish(i) {
        if (working) return
        working = true
        message = qsTr("Signing in with %1…").arg(sfAccounts[i].name)
        Store.useSailfishAccount(sfAccounts[i].id)
    }
    function connectManual() {
        if (working) return
        if (serverField.text.trim() === "" || userField.text.trim() === "" || passField.text === "") {
            message = qsTr("Fill in server, username and app password")
            nav.select(serverField.text.trim() === "" ? serverField : userField.text.trim() === "" ? userField : passField)
            return
        }
        working = true
        message = qsTr("Connecting…")
        Store.login(serverField.text, userField.text, passField.text, page.insecure)
    }
    function logout() {
        if (!logoutArmed) {
            logoutArmed = true
            message = Store.pendingChanges > 0
                    ? qsTr("%n change(s) not uploaded yet will be lost. Press OK again to log out.", "", Store.pendingChanges)
                    : qsTr("Press OK again to log out")
            return
        }
        logoutArmed = false
        Store.logout()
        mode = ""
        serverField.text = ""; userField.text = ""; passField.text = ""
        message = qsTr("Logged out")
        flick.contentY = 0
        focusTimer.target = "chooseSailfish"
        focusTimer.start()
    }
    onLogoutArmedChanged: if (!logoutArmed) message = ""

    Connections {
        target: Store
        onLoginFinished: {
            page.working = false
            page.message = message
            if (ok) {
                passField.text = ""
                page.mode = ""
                closeTimer.start()
            }
        }
        onSyncingChanged: if (!Store.syncing && page.working && Store.status) page.message = Store.status
    }
    Connections {
        target: nav
        onIndexChanged: page.logoutArmed = false
    }
    Timer {
        id: closeTimer
        interval: 900
        onTriggered: {
            if (page.status === PageStatus.Active && pageStack.currentPage === page && pageStack.depth > 1) pageStack.pop()
            else nav.select(doneRow)
        }
    }

    DeferredBack { id: back; page: page }

    // Back / Left: out of a connection method to the choice, else back to the tasks.
    function stepBack() {
        if (!Store.configured && mode !== "") setMode("")
        else if (Store.configured) back.trigger()
    }

    function handleKey(k, pressed, autoRepeat, inText) {
        if (!pressed) {
            if (Util.isBack(k) && !autoRepeat) stepBack()
            return
        }
        if (k === Qt.Key_Down) { nav.go(1); return }
        if (k === Qt.Key_Up) { nav.go(-1); return }
        if (autoRepeat || Util.isBack(k)) return
        var c = nav.current
        if (Util.isOk(k)) {
            if (c === chooseSailfishRow) setMode("sailfish")
            else if (c === chooseManualRow) setMode("manual")
            else if (c === serverField || c === userField) nav.go(1)
            else if (c === passField || c === connectRow) connectManual()
            else if (c === insecureRow) page.insecure = !page.insecure
            else if (c === recheckRow) recheck()
            else if (c === otherWayRow) setMode("")
            else if (c === logoutRow) logout()
            else if (c === keysRow) pageStack.push(Qt.resolvedUrl("KeyTestPage.qml"))
            else if (c === helpRow) pageStack.push(Qt.resolvedUrl("HelpPage.qml"))
            else if (c === doneRow) back.trigger()
            else if (c && c.accountIndex !== undefined) useSailfish(c.accountIndex)
        } else if ((k === Qt.Key_Left || k === Qt.Key_Right) && c === insecureRow) {
            page.insecure = !page.insecure
        } else if (k === Qt.Key_Left && !inText) {
            stepBack()
        }
    }

    CompactHeader {
        id: header
        title: qsTr("Account")
        description: Store.configured ? Store.accountLabel
                     : page.mode === "sailfish" ? qsTr("Sailfish account")
                     : page.mode === "manual" ? qsTr("Nextcloud login")
                     : qsTr("Not connected")
        busy: page.working || Store.syncing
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
            items: {
                var a = [chooseSailfishRow, chooseManualRow]
                for (var i = 0; i < accRepeater.count; i++) if (accRepeater.itemAt(i)) a.push(accRepeater.itemAt(i))
                return a.concat([serverField, userField, passField, insecureRow, connectRow, recheckRow, otherWayRow,
                                 logoutRow, keysRow, helpRow, doneRow])
            }
        }

        Column {
            id: form
            width: parent.width

            // ---- connected
            SectionHeader { visible: Store.configured; text: qsTr("Connected") }
            Label {
                visible: Store.configured
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: Store.accountSource === "sailfish"
                      ? qsTr("Using the CalDAV account from Settings → Accounts:\n%1").arg(Store.accountLabel)
                      : qsTr("Signed in to Nextcloud as\n%1").arg(Store.accountLabel)
            }
            Item { visible: Store.configured; width: 1; height: Theme.paddingMedium }
            KeyRow {
                id: logoutRow
                visible: Store.configured
                text: page.logoutArmed ? qsTr("Confirm log out") : qsTr("Log out")
                description: Store.accountSource === "sailfish"
                             ? qsTr("Stops using this account here (it stays in Settings → Accounts) and clears the tasks stored by the app. Then choose how to connect.")
                             : qsTr("Forgets the login and the tasks stored by the app. Then choose how to connect.")
                current: nav.current === logoutRow
                onClicked: { nav.select(logoutRow); page.logout() }
            }

            // ---- not connected: choose
            SectionHeader { visible: page.choosing; text: qsTr("How do you want to connect?") }
            KeyRow {
                id: chooseSailfishRow
                visible: page.choosing
                text: qsTr("Sailfish account")
                value: page.sfAccounts.length === 0 ? qsTr("none set up") : ""
                description: qsTr("Use the CalDAV account from Settings → Accounts")
                current: nav.current === chooseSailfishRow
                onClicked: { nav.select(chooseSailfishRow); page.setMode("sailfish") }
            }
            KeyRow {
                id: chooseManualRow
                visible: page.choosing
                text: qsTr("Nextcloud login")
                description: qsTr("Type your server, username and app password")
                current: nav.current === chooseManualRow
                onClicked: { nav.select(chooseManualRow); page.setMode("manual") }
            }

            // ---- Sailfish account
            SectionHeader { visible: !Store.configured && page.mode === "sailfish"; text: qsTr("Sailfish accounts") }
            Label {
                visible: !Store.configured && page.mode === "sailfish" && page.sfAccounts.length === 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("No CalDAV account in Settings → Accounts. Add one there, or choose another way.")
            }
            Label {
                visible: !Store.configured && page.mode === "sailfish" && page.sfAccounts.length === 0 && page.sfReport !== ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryHighlightColor
                text: page.sfReport
            }
            Repeater {
                id: accRepeater
                model: page.sfAccounts
                KeyRow {
                    id: accRow
                    property int accountIndex: index
                    visible: !Store.configured && page.mode === "sailfish"
                    text: modelData.name
                    description: modelData.server.replace(/^https?:\/\//, "")
                    value: modelData.enabled ? "" : qsTr("sync off")
                    current: nav.current === accRow
                    onClicked: { nav.select(accRow); page.useSailfish(index) }
                }
            }

            // ---- Nextcloud login
            SectionHeader { visible: !Store.configured && page.mode === "manual"; text: qsTr("Sign in to Nextcloud") }
            TextField {
                id: serverField
                visible: !Store.configured && page.mode === "manual"
                width: parent.width
                label: qsTr("Server")
                placeholderText: "cloud.example.com"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: nav.go(1)
                onActiveFocusChanged: if (activeFocus) nav.select(serverField)
            }
            TextField {
                id: userField
                visible: serverField.visible
                width: parent.width
                label: qsTr("Username")
                placeholderText: label
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: nav.go(1)
                onActiveFocusChanged: if (activeFocus) nav.select(userField)
            }
            PasswordField {
                id: passField
                visible: serverField.visible
                width: parent.width
                label: qsTr("App password")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.connectManual()
                onActiveFocusChanged: if (activeFocus) nav.select(passField)
            }
            KeyRow {
                id: insecureRow
                visible: serverField.visible
                text: qsTr("Self-signed certificate")
                value: page.insecure ? qsTr("Allow") : qsTr("No")
                stepper: true
                current: nav.current === insecureRow
                onClicked: { nav.select(insecureRow); page.insecure = !page.insecure }
                onStepLeft: page.insecure = !page.insecure
                onStepRight: page.insecure = !page.insecure
            }
            KeyRow {
                id: connectRow
                visible: serverField.visible
                button: true
                text: page.working ? qsTr("Connecting…") : qsTr("Sign in")
                current: nav.current === connectRow
                onClicked: { nav.select(connectRow); page.connectManual() }
            }

            KeyRow {
                id: recheckRow
                visible: !Store.configured && page.mode === "sailfish" && page.sfAccounts.length === 0
                text: qsTr("Check again")
                description: qsTr("After adding an account in Settings → Accounts")
                current: nav.current === recheckRow
                onClicked: { nav.select(recheckRow); page.recheck() }
            }
            KeyRow {
                id: otherWayRow
                visible: !Store.configured && page.mode !== ""
                text: qsTr("Choose another way")
                description: page.mode === "sailfish" ? qsTr("Sign in to Nextcloud by hand instead")
                                                      : qsTr("Use the account from Settings → Accounts instead")
                current: nav.current === otherWayRow
                onClicked: { nav.select(otherWayRow); page.setMode("") }
            }

            SectionHeader { text: qsTr("More") }
            KeyRow {
                id: keysRow
                text: qsTr("Key tester")
                description: qsTr("Shows what each phone key sends")
                current: nav.current === keysRow
                onClicked: { nav.select(keysRow); pageStack.push(Qt.resolvedUrl("KeyTestPage.qml")) }
            }
            KeyRow {
                id: helpRow
                text: qsTr("Help")
                current: nav.current === helpRow
                onClicked: { nav.select(helpRow); pageStack.push(Qt.resolvedUrl("HelpPage.qml")) }
            }
            KeyRow {
                id: doneRow
                visible: Store.configured
                button: true
                text: qsTr("Back to tasks")
                current: nav.current === doneRow
                onClicked: back.trigger()
            }
        }
        VerticalScrollDecorator { flickable: flick }
    }

    HintBar {
        id: hints
        anchors.bottom: parent.bottom
        status: page.message
        hint: qsTr("↑↓ move · OK select") + (Store.configured || page.mode !== "" ? qsTr(" · ← back") : "")
    }
}
