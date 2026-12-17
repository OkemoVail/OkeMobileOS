pragma ComponentBehavior: Bound
import QtQuick
import "AppStyle.js" as AppStyle

// One home/Today widget, iOS style. `kind` picks the face; the data comes in
// through plain properties so every face is live (time, notes text, events,
// demo weather, a running timer). Size is set by the caller (small = 2x2
// cells, medium = 4x2). Tapping is handled by the caller.
Item {
    id: w
    property string kind: "clock"
    property date now: new Date()
    property string typeface: "Noto Sans"
    property string note: ""
    property var events: ({})
    property int temp: 0
    property string cond: "sun"
    property string condName: ""
    property string city: "Demo City"
    property int high: 0
    property int low: 0
    property var hourly: []
    property color notesSurface: "#171e2b"
    property color notesInk: "#eef5ff"
    property color notesAccent: "#69d3ff"
    property string timerText: ""
    property real timerFraction: 0
    property bool timerRunning: false
    property bool pressed: false
    readonly property bool medium: width > height * 1.5
    readonly property color calendarAccent: AppStyle.calendarAccent
    readonly property color clockAccent: AppStyle.clockAccent

    function upcoming() {
        // Next three events from today on.
        const out = []
        const keys = Object.keys(events).sort()
        const today = Qt.formatDate(now, "yyyy-MM-dd")
        for (const k of keys) {
            if (k < today) continue
            for (const e of events[k]) out.push({ day: k === today ? "Today" : Qt.formatDate(new Date(k + "T00:00"), "ddd d MMM"), time: e.time, title: e.title })
            if (out.length >= 3) break
        }
        return out.slice(0, 3)
    }

    // Interactive owners supply the shell's shared PressMotion scale.

    component Label: Text { color: "#ffffff"; font.family: w.typeface; font.pixelSize: 13 }

    Rectangle {
        id: face
        anchors.fill: parent; radius: 22
        objectName: "widgetSurface"
        color: ({ clock: AppStyle.clockSurface, calendar: "#ffffff", upnext: "#ffffff", notes: w.notesSurface, weather: "transparent", timer: AppStyle.clockSurface, battery: "#1c1c1e" })[w.kind] || "#1c1c1e"
        gradient: w.kind === "weather" ? sky : null
        Gradient {
            id: sky
            GradientStop { position: 0; color: AppStyle.weatherTop(w.cond) }
            GradientStop { position: 1; color: AppStyle.weatherBottom(w.cond) }
        }
    }

    // Analog clock.
    Item {
        visible: w.kind === "clock"
        anchors.fill: parent
        readonly property real d: Math.min(width, height) - 20
        Rectangle {
            id: dial
            anchors.centerIn: parent; width: parent.d; height: width; radius: width / 2; color: "#ffffff"
            Repeater {
                model: 12
                delegate: Item {
                    id: tick
                    required property int index
                    anchors.fill: parent; rotation: index * 30
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 5; width: tick.index % 3 === 0 ? 3 : 1.5; height: tick.index % 3 === 0 ? 9 : 6; radius: 1; color: "#1c1c1e" }
                }
            }
            Repeater {
                model: [12, 3, 6, 9]
                delegate: Item {
                    required property int modelData
                    required property int index
                    anchors.fill: parent
                    Label { text: parent.modelData; color: "#1c1c1e"; font.pixelSize: 13; font.weight: Font.DemiBold
                            x: parent.width / 2 + Math.sin(parent.index * Math.PI / 2) * parent.width * 0.33 - width / 2
                            y: parent.height / 2 - Math.cos(parent.index * Math.PI / 2) * parent.height * 0.33 - height / 2 }
                }
            }
            Item { // hour
                anchors.fill: parent
                rotation: (w.now.getHours() % 12) * 30 + w.now.getMinutes() * 0.5
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.26; width: 5; height: parent.height * 0.26; radius: 2.5; color: "#1c1c1e" }
            }
            Item { // minute
                anchors.fill: parent
                rotation: w.now.getMinutes() * 6 + w.now.getSeconds() * 0.1
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.1; width: 3.5; height: parent.height * 0.42; radius: 1.75; color: "#1c1c1e" }
            }
            Item { // second
                objectName: "widgetSecondHand"
                anchors.fill: parent
                rotation: w.now.getSeconds() * 6
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.08; width: 1.5; height: parent.height * 0.5; color: "#ff9500" }
            }
            Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "#ff9500" }
        }
    }

    // Calendar (small: day + next event; medium: plus a mini month).
    Item {
        visible: w.kind === "calendar"
        anchors.fill: parent
        Label { x: 14; y: 12; text: Qt.formatDate(w.now, "dddd").toUpperCase(); color: w.calendarAccent; font.pixelSize: 11; font.weight: Font.Bold }
        Label { x: 12; y: 24; text: w.now.getDate(); color: "#1c1c1e"; font.pixelSize: 44; font.weight: Font.Light }
        Column {
            x: 14; y: 84; width: parent.width - 28; spacing: 2
            readonly property var next: w.upcoming()
            Label { visible: parent.next.length === 0; text: "No events today"; color: "#8e8e93"; font.pixelSize: 12 }
            Repeater {
                model: parent.next.slice(0, 2)
                delegate: Row {
                    id: calRow
                    required property var modelData
                    spacing: 6
                    Rectangle { width: 3; height: 26; radius: 1.5; color: w.calendarAccent }
                    Column {
                        Label { text: calRow.modelData.title; color: "#1c1c1e"; font.pixelSize: 12; font.weight: Font.DemiBold; width: w.width - 46; elide: Text.ElideRight }
                        Label { text: calRow.modelData.day + " · " + calRow.modelData.time; color: "#8e8e93"; font.pixelSize: 10 }
                    }
                }
            }
        }
    }

    // Up Next (medium list).
    Item {
        visible: w.kind === "upnext"
        anchors.fill: parent
        Label { x: 16; y: 12; text: "UP NEXT"; color: w.calendarAccent; font.pixelSize: 11; font.weight: Font.Bold }
        Column {
            x: 16; y: 34; width: parent.width - 32; spacing: 6
            readonly property var next: w.upcoming()
            Label { visible: parent.next.length === 0; text: "No upcoming events"; color: "#8e8e93" }
            Repeater {
                model: parent.next
                delegate: Row {
                    id: upRow
                    required property var modelData
                    spacing: 8
                    Rectangle { width: 3; height: 28; radius: 1.5; color: w.calendarAccent }
                    Column {
                        Label { text: upRow.modelData.title; color: "#1c1c1e"; font.weight: Font.DemiBold; width: w.width - 52; elide: Text.ElideRight }
                        Label { text: upRow.modelData.day + " · " + upRow.modelData.time; color: "#8e8e93"; font.pixelSize: 11 }
                    }
                }
            }
        }
    }

    // Notes: the live scratchpad text.
    Item {
        visible: w.kind === "notes"
        anchors.fill: parent
        Label { x: 14; y: 12; text: "Notes"; color: w.notesAccent; font.pixelSize: 13; font.weight: Font.Bold }
        Label {
            objectName: "notesWidgetText"
            x: 14; y: 44; width: parent.width - 28; height: parent.height - 56
            text: w.note.trim() === "" ? "No notes" : w.note
            color: w.notesInk; font.pixelSize: 12; wrapMode: Text.Wrap; elide: Text.ElideRight
            lineHeight: 1.15
        }
    }

    // Weather (small: now; medium: plus hourly).
    Item {
        visible: w.kind === "weather"
        anchors.fill: parent
        Label { objectName: "weatherWidgetCity"; x: 14; y: 12; text: w.city; font.pixelSize: 14; font.weight: Font.DemiBold }
        Label { objectName: "weatherWidgetTemp"; x: 12; y: 28; text: w.temp + "°"; font.pixelSize: 44; font.weight: Font.Light }
        WeatherGlyph { objectName: "weatherWidgetConditionIcon"; x: w.medium ? 96 : parent.width - 46; y: 44; kind: w.cond; s: 28 }
        Label { objectName: "weatherWidgetCondition"; x: 14; width: w.medium ? 125 : parent.width - 28; elide: Text.ElideRight; anchors.bottom: parent.bottom; anchors.bottomMargin: 30; text: w.condName || "Sunny"; font.pixelSize: 12; font.weight: Font.DemiBold }
        Label { x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 13; text: "H:" + w.high + "° L:" + w.low + "°"; font.pixelSize: 12 }
        Row {
            visible: w.medium
            objectName: "weatherWidgetHourly"
            x: 148; y: 24; spacing: 0
            Repeater {
                model: w.hourly.slice(1, 6)
                delegate: Column {
                    id: hourCol
                    required property int index
                    required property var modelData
                    spacing: 6
                    width: Math.max(20, (w.width - 162) / 5)
                    readonly property int hour: modelData.hour
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: (hourCol.hour < 10 ? "0" : "") + hourCol.hour; font.pixelSize: 11; opacity: 0.85 }
                    WeatherGlyph { anchors.horizontalCenter: parent.horizontalCenter; kind: hourCol.modelData.cond; s: 20 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: hourCol.modelData.temp + "°"; font.pixelSize: 13 }
                }
            }
        }
    }

    // Timer (live when the Clock app's timer runs).
    Item {
        visible: w.kind === "timer"
        anchors.fill: parent
        Label { x: 14; y: 12; text: "Timer"; color: w.clockAccent; font.pixelSize: 13; font.weight: Font.Bold }
        Label { x: 14; y: 34; text: w.timerRunning ? w.timerText : "Not running"; font.pixelSize: w.timerRunning ? 34 : 15; font.weight: Font.Light }
        Rectangle {
            x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; width: parent.width - 28; height: 6; radius: 3; color: "#3a3a3c"
            Rectangle { width: parent.width * w.timerFraction; height: 6; radius: 3; color: w.clockAccent }
        }
    }

    // Battery (the shell has no battery service: shows the demo level).
    Item {
        visible: w.kind === "battery"
        anchors.fill: parent
        Rectangle {
            anchors.centerIn: parent; width: Math.min(parent.width, parent.height) * 0.62; height: width; radius: width / 2
            color: "transparent"; border.width: 7; border.color: "#30d158"
            SignalIcon { anchors.centerIn: parent; width: 28; height: 28; symbol: "battery"; ink: "#ffffff" }
        }
        Label { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 10; text: "Demo · 100%"; font.pixelSize: 11; opacity: 0.8 }
    }
}
