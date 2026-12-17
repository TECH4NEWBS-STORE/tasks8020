import QtQuick 2.0
import Sailfish.Silica 1.0

// Form row for D-pad screens: highlighted when it is the page's current row.
// OK activates, Left/Right step the value (the page calls stepLeft/stepRight).
BackgroundItem {
    id: row
    property alias text: lbl.text
    property string value: ""
    property string description: ""
    property bool current: false
    property bool stepper: false
    property color accent: Theme.highlightColor
    property bool button: false

    signal stepLeft()
    signal stepRight()

    width: parent ? parent.width : 0
    height: Theme.itemSizeSmall + (descLbl.visible ? descLbl.height + Theme.paddingSmall : 0)
    highlighted: down || current

    Rectangle {
        width: Theme.paddingSmall; height: parent.height
        color: Theme.highlightColor
        visible: row.current
    }
    Label {
        id: lbl
        anchors {
            left: parent.left; leftMargin: Theme.horizontalPageMargin
            right: row.button ? parent.right : valueRow.left; rightMargin: Theme.paddingMedium
            top: parent.top; topMargin: (Theme.itemSizeSmall - height) / 2
        }
        horizontalAlignment: row.button ? Text.AlignHCenter : Text.AlignLeft
        truncationMode: TruncationMode.Fade
        font.bold: row.current
        color: row.button ? row.accent : (row.highlighted ? Theme.highlightColor : Theme.primaryColor)
    }
    Row {
        id: valueRow
        visible: !row.button
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: lbl.verticalCenter }
        spacing: Theme.paddingSmall
        IconButton {
            visible: row.stepper
            width: Theme.iconSizeSmall; height: Theme.iconSizeSmall
            icon.source: "image://theme/icon-s-arrow-left?" + (row.highlighted ? Theme.highlightColor : Theme.secondaryColor)
            onClicked: row.stepLeft()
            anchors.verticalCenter: parent.verticalCenter
        }
        Label {
            text: row.value
            color: row.highlighted ? Theme.highlightColor : Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
            anchors.verticalCenter: parent.verticalCenter
            truncationMode: TruncationMode.Fade
            width: Math.min(implicitWidth, row.width * 0.55)
        }
        IconButton {
            visible: row.stepper
            width: Theme.iconSizeSmall; height: Theme.iconSizeSmall
            icon.source: "image://theme/icon-s-arrow-right?" + (row.highlighted ? Theme.highlightColor : Theme.secondaryColor)
            onClicked: row.stepRight()
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Label {
        id: descLbl
        visible: row.description.length > 0
        text: row.description
        anchors { left: lbl.left; right: parent.right; rightMargin: Theme.horizontalPageMargin; top: lbl.bottom }
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
    }
}
