import QtQuick 2.0
import Sailfish.Silica 1.0

// Footer: last status message plus the keys that work on this screen.
Column {
    id: bar
    property string hint
    property string status
    width: parent ? parent.width : 0
    spacing: Theme.paddingSmall / 2
    Separator { width: parent.width; color: Theme.primaryColor }
    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: bar.status.length > 0
        text: bar.status
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.highlightColor
    }
    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        text: bar.hint
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeTiny
        color: Theme.secondaryColor

    }
}
