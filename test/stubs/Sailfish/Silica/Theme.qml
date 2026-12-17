pragma Singleton
import QtQuick 2.0
import "."
QtObject {
    property color primaryColor: "#ffffff"
    property color secondaryColor: "#a6ffffff"
    property color highlightColor: "#87cefa"
    property color secondaryHighlightColor: "#9987cefa"
    property color highlightBackgroundColor: "#2a7fbf"
    property color highlightDimmerColor: "#102030"
    property color errorColor: "#ff4d4d"
    property int itemSizeExtraSmall: 70; property int itemSizeSmall: 80; property int itemSizeMedium: 100
    property int itemSizeLarge: 110; property int itemSizeHuge: 180
    property int fontSizeTiny: 20; property int fontSizeExtraSmall: 24; property int fontSizeSmall: 28
    property int fontSizeMedium: 32; property int fontSizeLarge: 40; property int fontSizeHuge: 64
    property int paddingSmall: 6; property int paddingMedium: 12; property int paddingLarge: 24
    property int horizontalPageMargin: 24
    property int iconSizeMedium: 64; property int iconSizeSmall: 32; property int iconSizeExtraSmall: 24; property int itemSizeExtraLarge: 140
    property string fontFamilyHeading: "sans"
    property string fontFamily: "DejaVu Sans"
    property real pixelRatio: 1.0
    function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
}
