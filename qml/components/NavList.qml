import QtQuick 2.0
import Sailfish.Silica 1.0

// List moved by the page's handleKey(): wrap-around Up/Down, 2/8 page, 0 top.
SilicaListView {
    id: list

    property bool wrap: true
    property int pageStep: Math.max(1, Math.floor(height / Theme.itemSizeSmall) - 1)

    clip: true
    currentIndex: 0
    highlightFollowsCurrentItem: true
    highlightMoveDuration: 70
    highlightResizeDuration: 0
    highlightRangeMode: ListView.ApplyRange
    preferredHighlightBegin: height * 0.2
    preferredHighlightEnd: height * 0.8
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: height

    highlight: Rectangle {
        width: list.width
        color: Theme.highlightBackgroundColor
        opacity: 0.45
    }

    VerticalScrollDecorator { flickable: list }

    function move(delta, allowWrap) {
        if (count === 0) return
        var i = currentIndex + delta
        if (i < 0) i = (allowWrap && wrap && currentIndex === 0) ? count - 1 : 0
        else if (i >= count) i = (allowWrap && wrap && currentIndex === count - 1) ? 0 : count - 1
        currentIndex = i
    }

    // Returns true when the key moved the list.
    function handleKey(k, autoRepeat) {
        if (k === Qt.Key_Down) move(1, !autoRepeat)
        else if (k === Qt.Key_Up) move(-1, !autoRepeat)
        else if (k === Qt.Key_2 || k === Qt.Key_PageUp) move(-pageStep, false)
        else if (k === Qt.Key_8 || k === Qt.Key_PageDown) move(pageStep, false)
        else if (k === Qt.Key_0 || k === Qt.Key_Home) { if (count > 0) { currentIndex = 0; positionViewAtBeginning() } }
        else if (k === Qt.Key_End) { if (count > 0) currentIndex = count - 1 }
        else return false
        return true
    }
}
