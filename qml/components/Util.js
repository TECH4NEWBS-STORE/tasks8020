.pragma library

var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function isoDate(d) {
    function z(n) { return (n < 10 ? "0" : "") + n }
    return d.getFullYear() + "-" + z(d.getMonth() + 1) + "-" + z(d.getDate())
}
function parseIso(s) {
    var p = s.split("-")
    return new Date(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10))
}
function daysFromToday(iso) {
    if (!iso) return 0
    var t = new Date(); t.setHours(0, 0, 0, 0)
    return Math.round((parseIso(iso) - t) / 86400000)
}
function dueLabel(iso) {
    if (!iso) return ""
    var n = daysFromToday(iso)
    if (n === 0) return qsTr("Today")
    if (n === 1) return qsTr("Tomorrow")
    if (n === -1) return qsTr("Yesterday")
    if (n < 0) return qsTr("%1 days overdue").arg(-n)
    var d = parseIso(iso)
    if (n < 7) return days[d.getDay()]
    return days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()]
}
function longDate(iso) {
    if (!iso) return qsTr("None")
    var d = parseIso(iso)
    var n = daysFromToday(iso)
    var rel = n === 0 ? qsTr("Today") : n === 1 ? qsTr("Tomorrow") : n === -1 ? qsTr("Yesterday") : ""
    return rel ? rel : days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()]
}
function priorityName(p) {
    if (p >= 1 && p <= 4) return qsTr("High")
    if (p === 5) return qsTr("Medium")
    if (p >= 6 && p <= 9) return qsTr("Low")
    return qsTr("None")
}
function priorityMarks(p) {
    if (p >= 1 && p <= 4) return "!!!"
    if (p === 5) return "!!"
    if (p >= 6 && p <= 9) return "!"
    return ""
}
function isOk(k) { return k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select || k === Qt.Key_Space }
function isBack(k) { return k === Qt.Key_Back || k === Qt.Key_Escape || k === Qt.Key_Backspace }
