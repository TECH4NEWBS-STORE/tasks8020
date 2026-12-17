import QtQuick 2.0
import Sailfish.Silica 1.0

// Back that cooperates with Sailfish's own back key handling: wait a moment and
// only pop if the system hasn't already started leaving the page.
Timer {
    property Item page
    interval: 200
    function trigger() { if (!running) start() }
    onTriggered: {
        if (page && page.status === PageStatus.Active && !pageStack.busy
                && pageStack.currentPage === page && pageStack.depth > 1)
            pageStack.pop()
    }
}
