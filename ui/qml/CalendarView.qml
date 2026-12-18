pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "AppStyle.js" as AppStyle

// Calendar app (iOS layout): month grid with today in red, tap a day to see
// its events, arrows or a sideways swipe change month, "+" adds an event to
// the selected day. Events live in memory for this session (shared with the
// Calendar widgets through `events`).
Item {
    id: view
    property date now: new Date()
    property string typeface: "Noto Sans"
    property bool reducedMotion: false
    // { "yyyy-MM-dd": [ { time, title } ] }
    property var events: ({})
    signal eventsEdited(var events)
    property int year: now.getFullYear()
    property int month: now.getMonth()
    property date selected: now
    readonly property color red: AppStyle.calendarAccent

    function key(d) { return Qt.formatDate(d, "yyyy-MM-dd") }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function shiftMonth(n) {
        let m = month + n, y = year
        while (m < 0) { m += 12; --y }
        while (m > 11) { m -= 12; ++y }
        month = m; year = y
        if (reducedMotion) slide.jump(0)
        else { if (!slide.running) slide.jump(n > 0 ? 40 : -40); slide.go(0, null, 0.26, 1) }
    }
    function goToday() { year = now.getFullYear(); month = now.getMonth(); selected = now }
    function addEvent(title, time) {
        if (!title.trim()) return
        const e = Object.assign({}, events), k = key(selected)
        e[k] = (e[k] || []).concat([{ time: time || "All day", title: title.trim() }]).sort((a, b) => a.time.localeCompare(b.time))
        eventsEdited(e)
    }
    function removeEvent(i) {
        const e = Object.assign({}, events), k = key(selected)
        e[k] = e[k].filter((x, j) => j !== i)
        if (!e[k].length) delete e[k]
        eventsEdited(e)
    }
    readonly property var dayEvents: events[key(selected)] || []

    Rectangle { anchors.fill: parent; color: "#ffffff" }
    component Label: Text { color: "#1c1c1e"; font.family: view.typeface; font.pixelSize: 15 }

    Label { x: 20; y: 50; text: Qt.formatDate(new Date(view.year, view.month, 1), "yyyy"); color: view.red; font.pixelSize: 15; font.weight: Font.Medium }
    Label { objectName: "calendarMonth"; x: 20; y: 70; text: Qt.formatDate(new Date(view.year, view.month, 1), "MMMM"); font.pixelSize: 32; font.weight: Font.Bold }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 12; y: 72; spacing: 4
        Repeater {
            model: [-1, 1]
            delegate: Item {
                id: arrow
                required property int modelData
                objectName: arrow.modelData < 0 ? "calendarPrev" : "calendarNext"
                width: 44; height: 44
                Label { anchors.centerIn: parent; text: arrow.modelData < 0 ? "‹" : "›"; color: view.red; font.pixelSize: 30 }
                TapHandler { onTapped: view.shiftMonth(arrow.modelData) }
            }
        }
    }
    Row {
        x: 12; y: 122
        Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]
            delegate: Label { required property string modelData; width: (view.width - 24) / 7; horizontalAlignment: Text.AlignHCenter
                              text: modelData; font.pixelSize: 12; color: "#8e8e93" }
        }
    }
    Grid {
        id: monthGrid
        objectName: "calendarGrid"
        x: 12; y: 146; columns: 7
        readonly property real cell: (view.width - 24) / 7
        readonly property int lead: (new Date(view.year, view.month, 1).getDay() + 6) % 7   // Monday first
        readonly property int days: new Date(view.year, view.month + 1, 0).getDate()
        transform: Translate { id: shift; x: slide.value }
        Repeater {
            model: 42
            delegate: Item {
                id: day
                required property int index
                readonly property int n: index - monthGrid.lead + 1
                readonly property bool real: n >= 1 && n <= monthGrid.days
                readonly property date date: new Date(view.year, view.month, n)
                readonly property bool today: real && view.sameDay(date, view.now)
                readonly property bool picked: real && view.sameDay(date, view.selected)
                objectName: real ? "calendarDay" + n : ""
                visible: index < 35 || monthGrid.lead + monthGrid.days > 35
                width: monthGrid.cell; height: 46
                Rectangle {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -4
                    width: 36; height: 36; radius: 18
                    visible: day.picked || day.today
                    color: day.today ? view.red : day.picked ? "#1c1c1e" : "transparent"
                }
                Label {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -4
                    visible: day.real; text: day.n
                    color: day.today || day.picked ? "#ffffff" : (day.index % 7 > 4 ? "#8e8e93" : "#1c1c1e")
                    font.pixelSize: 18; font.weight: day.today ? Font.DemiBold : Font.Normal
                }
                Rectangle {   // event dot
                    visible: day.real && !!view.events[view.key(day.date)]
                    width: 5; height: 5; radius: 2.5; color: "#8e8e93"
                    anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 7
                }
                TapHandler { enabled: day.real; onTapped: view.selected = day.date }
            }
        }
    }
    MotionValue { id: slide; reducedMotion: view.reducedMotion; precision: 0.05 }
    // Month swipe.
    DragHandler {
        target: null; yAxis.enabled: false
        onActiveChanged: if (!active) {
            const dx = centroid.scenePosition.x - centroid.scenePressPosition.x
            if (Math.abs(dx) > 50) view.shiftMonth(dx < 0 ? 1 : -1)
        }
    }

    Rectangle { x: 0; y: 430; width: parent.width; height: 1; color: "#e5e5ea" }
    Label { x: 20; y: 444; text: Qt.formatDate(view.selected, "dddd d MMMM"); font.pixelSize: 17; font.weight: Font.DemiBold }
    Column {
        objectName: "calendarEvents"
        x: 20; y: 476; width: parent.width - 40; spacing: 8
        Label { visible: view.dayEvents.length === 0; text: "No events"; color: "#8e8e93" }
        Repeater {
            model: view.dayEvents
            delegate: Rectangle {
                id: ev
                required property var modelData
                required property int index
                width: parent.width; height: 44; radius: 10; color: "#fff0ef"
                Rectangle { width: 4; height: parent.height - 12; radius: 2; x: 8; y: 6; color: view.red }
                Label { x: 22; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 120; elide: Text.ElideRight
                        text: ev.modelData.title; font.weight: Font.Medium }
                Label { anchors.right: parent.right; anchors.rightMargin: 40; anchors.verticalCenter: parent.verticalCenter; text: ev.modelData.time; color: "#8e8e93"; font.pixelSize: 13 }
                Label { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "×"; color: "#8e8e93"; font.pixelSize: 20
                        TapHandler { margin: 10; onTapped: view.removeEvent(ev.index) } }
            }
        }
        Row {
            spacing: 8
            TextField {
                id: newEvent
                objectName: "calendarNewEvent"
                width: view.width - 40 - 52; height: 40
                placeholderText: "New event"
                font.family: view.typeface; font.pixelSize: 15
                color: "#1c1c1e"; placeholderTextColor: "#8e8e93"
                background: Rectangle { radius: 10; color: "#f2f2f7" }
                leftPadding: 12
                onAccepted: { view.addEvent(text, ""); text = "" }
            }
            Rectangle {
                objectName: "calendarAdd"
                width: 44; height: 40; radius: 10; color: view.red
                Label { anchors.centerIn: parent; text: "+"; color: "#ffffff"; font.pixelSize: 24 }
                TapHandler { onTapped: { view.addEvent(newEvent.text, ""); newEvent.text = "" } }
            }
        }
    }
}
