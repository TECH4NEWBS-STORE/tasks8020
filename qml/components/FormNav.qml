import QtQuick 2.0
import Sailfish.Silica 1.0

// Moves a "current row" through a form with Up/Down. Text fields get real focus
// (so the keypad types into them); other rows are only highlighted while this
// item holds focus, so no text field swallows the keys.
Item {
    id: nav
    property var items: []
    property Flickable flickable
    property int index: 0
    readonly property Item current: (index >= 0 && index < items.length) ? items[index] : null

    width: 0; height: 0

    function isText(it) { return it !== null && it !== undefined && it.cursorPosition !== undefined }
    function currentIsText() { return isText(current) }

    function focusCurrent() {
        var it = current
        if (!it) return
        if (isText(it)) it.forceActiveFocus()
        else nav.forceActiveFocus()
        ensureVisible(it)
    }
    function go(d) {
        var i = index
        do { i += d } while (i >= 0 && i < items.length && !items[i].visible)
        if (i < 0 || i >= items.length) return false
        index = i
        focusCurrent()
        return true
    }
    function select(it) {
        for (var i = 0; i < items.length; i++) {
            if (items[i] === it) {
                if (index !== i) { index = i; focusCurrent() }
                return
            }
        }
    }
    function first() {
        index = 0
        if (items.length > 0 && !items[0].visible) go(1)
        else focusCurrent()
    }
    function ensureVisible(item) {
        if (!flickable) return
        // The first row: show everything above it too (section headers, info text).
        var firstVisible = null
        for (var i = 0; i < items.length && !firstVisible; i++) if (items[i].visible) firstVisible = items[i]
        if (item === firstVisible) { flickable.contentY = 0; return }
        var p = item.mapToItem(flickable.contentItem, 0, 0)
        var pad = Theme.paddingLarge
        if (p.y - pad < flickable.contentY)
            flickable.contentY = Math.max(0, p.y - pad)
        else if (p.y + item.height + pad > flickable.contentY + flickable.height)
            flickable.contentY = Math.max(0, Math.min(flickable.contentHeight - flickable.height,
                                                      p.y + item.height - flickable.height + pad))
    }
}
