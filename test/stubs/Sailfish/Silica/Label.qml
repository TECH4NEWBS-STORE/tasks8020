import QtQuick 2.0
import "."
Text {
    property int truncationMode: 0
    color: Theme.primaryColor
    font.pixelSize: Theme.fontSizeMedium
    elide: truncationMode ? Text.ElideRight : Text.ElideNone
}
