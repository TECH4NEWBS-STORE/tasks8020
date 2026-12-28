import QtQuick 2.0
import Sailfish.Silica 1.0
import "components"
import "pages"

ApplicationWindow {
    id: appWindow
    initialPage: Component { ListsPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: Orientation.Portrait

    // Every hardware key arrives here first (see src/keyrouter.cpp), whatever has
    // focus, and goes to the page on top. That is what makes the D-pad reliable.
    function routeKey(key, pressed, autoRepeat, inText) {
        var p = pageStack.currentPage
        if (p && typeof p.handleKey === "function")
            p.handleKey(key, pressed, autoRepeat, inText)
    }
    Connections {
        target: KeyRouter
        onKey: appWindow.routeKey(key, pressed, autoRepeat, inText)
    }

    Binding {
        target: KeyRouter
        property: "backToSystem"
        value: !!(pageStack.currentPage && pageStack.currentPage.isHome === true)
    }

    // Opens the new-task screen from anywhere (cover action, "1" key) via Store.requestNewTask().
    Connections {
        target: Store
        onNewTaskRequested: {
            if (!Store.configured) return
            appWindow.activate()
            if (pageStack.busy) pageStack.completeAnimation()
            pageStack.push(Qt.resolvedUrl("pages/EditPage.qml"), { listUid: listUid })
        }
    }

    // Pull fresh tasks on start, and again whenever the app comes back to the
    // foreground (at most once a minute), so tasks added elsewhere show up.
    property double lastAutoSync: 0
    function autoSync() {
        if (!Store.configured || Store.syncing) return
        var now = Date.now()
        if (now - lastAutoSync < 60000) return
        lastAutoSync = now
        Store.sync()
    }
    Connections {
        target: Qt.application
        onStateChanged: if (Qt.application.state === Qt.ApplicationActive) appWindow.autoSync()
    }
    Component.onCompleted: autoSync()
}
