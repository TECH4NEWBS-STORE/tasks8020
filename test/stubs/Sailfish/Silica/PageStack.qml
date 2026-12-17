import QtQuick 2.0
import "."
// Mimics Silica: pop() animates (busy for 300 ms, page goes Deactivating=3) before removal.
Item {
    id: stack
    property var pages: []
    property int depth: pages.length
    property Item currentPage: pages.length ? pages[pages.length - 1] : null
    property bool busy: false
    property var _removing: []
    property int popCount: 0
    function _activate() {
        for (var i = 0; i < pages.length; i++) { pages[i].visible = (i === pages.length - 1); pages[i].status = 0 }
        if (currentPage) currentPage.status = 2
    }
    function push(src, props, op) {
        var c = (typeof src === "string" || String(src).indexOf("file:") === 0) ? Qt.createComponent(String(src)) : src
        if (c.status === Component.Error) { console.warn("PUSH ERROR", c.errorString()); return null }
        var p = c.createObject(stack, props || {})
        if (!p) { console.warn("PUSH createObject failed", src, c.errorString()); return null }
        pages = pages.concat([p]); _activate(); return p
    }
    function pop(target) {
        if (pages.length <= 1) return
        popCount++
        var a = pages.slice(), gone = []
        if (target) { while (a.length > 1 && a[a.length - 1] !== target) gone.push(a.pop()) }
        else gone.push(a.pop())
        for (var i = 0; i < gone.length; i++) gone[i].status = 3
        _removing = _removing.concat(gone)
        pages = a
        busy = true
        for (var k = 0; k < pages.length - 1; k++) pages[k].visible = false
        if (currentPage) { currentPage.visible = true; currentPage.status = 1 }
        anim.restart()
    }
    Timer {
        id: anim; interval: 300
        onTriggered: {
            for (var i = 0; i < stack._removing.length; i++) stack._removing[i].destroy()
            stack._removing = []
            stack.busy = false
            stack._activate()
        }
    }
    function completeAnimation() {}
    function find(fn) { for (var i = pages.length - 1; i >= 0; i--) if (fn(pages[i])) return pages[i]; return null }
}
