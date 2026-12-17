import QtQuick 2.0
import Sailfish.Silica 1.0

// Short header: the 640px-tall screen can't spare a full Silica PageHeader.
Item {
    id: header
    property alias title: titleLabel.text
    property alias description: descLabel.text
    property bool busy: false

    width: parent ? parent.width : 0
    height: Theme.itemSizeSmall + (descLabel.text.length > 0 ? descLabel.height : 0)

    Label {
        id: titleLabel
        anchors {
            left: parent.left; leftMargin: Theme.horizontalPageMargin
            right: busyInd.left; rightMargin: Theme.paddingMedium
            top: parent.top; topMargin: Theme.paddingMedium
        }
        font.pixelSize: Theme.fontSizeLarge
        font.family: Theme.fontFamilyHeading
        color: Theme.highlightColor
        truncationMode: TruncationMode.Fade
    }
    Label {
        id: descLabel
        anchors {
            left: titleLabel.left; right: parent.right; rightMargin: Theme.horizontalPageMargin
            top: titleLabel.bottom
        }
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryHighlightColor
        truncationMode: TruncationMode.Fade
    }
    BusyIndicator {
        id: busyInd
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: titleLabel.verticalCenter }
        size: BusyIndicatorSize.ExtraSmall
        running: header.busy
        width: running ? implicitWidth : 0
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width; height: 1
        color: Theme.rgba(Theme.highlightColor, 0.3)
    }
}
