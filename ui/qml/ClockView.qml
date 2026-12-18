pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "AppStyle.js" as AppStyle

// Clock app: World Clock, Alarms, Stopwatch and Timer tabs (iOS layout).
// Stopwatch and timer really run and keep running while the app is closed;
// the timer reports completion through `timerFinished`. Alarms are session
// toggles only (no background wake-ups).
Item {
    id: view
    property date now: new Date()
    property string typeface: "Noto Sans"
    property bool reducedMotion: false
    property string tab: "timer"
    signal timerFinished(string label)
    readonly property color ink: "#ffffff"
    readonly property color dimInk: "#8e8e93"
    readonly property color orange: AppStyle.clockAccent

    function pad(n) { return (n < 10 ? "0" : "") + n }
    function fmtWatch(ms) {
        const cs = Math.floor(ms / 10) % 100, s = Math.floor(ms / 1000) % 60, m = Math.floor(ms / 60000)
        return pad(m) + ":" + pad(s) + "," + pad(cs)
    }
    function fmtTimer(ms) {
        const t = Math.ceil(ms / 1000), h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60
        return (h > 0 ? h + ":" + pad(m) : pad(m)) + ":" + pad(s)
    }

    // ---- Stopwatch state ----
    property real watchBase: 0          // ms accumulated before the current run
    property real watchStart: 0         // Date.now() when the current run began
    property bool watchRunning: false
    property real watchNow: 0
    property var laps: []
    readonly property real watchMs: watchBase + (watchRunning ? watchNow - watchStart : 0)
    function watchToggle() {
        if (watchRunning) { watchBase += Date.now() - watchStart; watchRunning = false }
        else { watchStart = Date.now(); watchNow = watchStart; watchRunning = true }
    }
    function watchLapOrReset() {
        if (watchRunning) laps = [watchMs].concat(laps)
        else { watchBase = 0; laps = [] }
    }

    // ---- Timer state ----
    property real timerTotal: 5 * 60000
    property real timerEnd: 0
    property real timerLeft: timerTotal
    property bool timerRunning: false
    property bool timerActive: false    // started and not cancelled (may be paused)
    property real timerNow: 0
    readonly property real timerRemaining: timerRunning ? Math.max(0, timerEnd - timerNow) : timerLeft
    function timerStartPause() {
        if (timerRunning) { timerLeft = Math.max(0, timerEnd - Date.now()); timerRunning = false; return }
        if (!timerActive) { timerLeft = timerTotal; timerActive = true }
        timerEnd = Date.now() + timerLeft; timerNow = Date.now(); timerRunning = true
    }
    function timerCancel() { timerRunning = false; timerActive = false; timerLeft = timerTotal }
    // Public: start a timer of `minutes` straight away (home quick action).
    function startTimer(minutes) {
        timerCancel(); timerTotal = minutes * 60000; timerLeft = timerTotal; tab = "timer"; timerStartPause()
    }

    Timer {
        interval: 16; repeat: true
        running: view.watchRunning || view.timerRunning
        onTriggered: {
            const t = Date.now()
            if (view.watchRunning) view.watchNow = t
            if (view.timerRunning) {
                view.timerNow = t
                if (t >= view.timerEnd) {
                    view.timerRunning = false; view.timerActive = false; view.timerLeft = view.timerTotal
                    view.timerFinished(view.fmtTimer(view.timerTotal) + " timer")
                }
            }
        }
    }

    // ---- Alarms (session only) ----
    property var alarms: [{ time: "06:30", label: "Wake up", on: true }, { time: "07:15", label: "Alarm", on: false },
                          { time: "22:00", label: "Wind down", on: false }]
    function toggleAlarm(i) { const a = alarms.slice(); a[i] = Object.assign({}, a[i], { on: !a[i].on }); alarms = a }

    Rectangle { anchors.fill: parent; color: AppStyle.clockSurface }

    component Label: Text {
        color: view.ink; font.family: view.typeface; font.pixelSize: 15
    }
    component RoundButton: Item {
        id: rb
        property string text
        property color tint: "#333333"
        property color label: "#ffffff"
        signal clicked()
        width: 80; height: 80
        Rectangle { anchors.fill: parent; radius: width / 2; color: rb.tint; opacity: rbTap.pressed ? 0.6 : 1 }
        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: width / 2; color: "transparent"; border.width: 2; border.color: "#000000" }
        Label { anchors.centerIn: parent; text: rb.text; color: rb.label; font.pixelSize: 16; font.weight: Font.Medium }
        TapHandler { id: rbTap; onTapped: rb.clicked() }
    }

    Label {
        x: 20; y: 52
        text: ({ world: "World Clock", alarm: "Alarms", stopwatch: "Stopwatch", timer: "Timers" })[view.tab]
        font.pixelSize: 32; font.weight: Font.Bold
    }

    // World clock
    Column {
        objectName: "clockWorld"
        visible: view.tab === "world"
        x: 20; y: 112; width: view.width - 40; spacing: 0
        Repeater {
            model: [{ city: "Local", off: 0 }, { city: "London", off: null, tz: 0 }, { city: "New York", off: null, tz: -5 },
                    { city: "Tokyo", off: null, tz: 9 }]
            delegate: Item {
                id: row
                required property var modelData
                width: parent.width; height: 78
                readonly property date t: modelData.off === 0 ? view.now
                    : new Date(view.now.getTime() + view.now.getTimezoneOffset() * 60000 + modelData.tz * 3600000)
                Rectangle { width: parent.width; height: 1; color: "#2c2c2e"; anchors.bottom: parent.bottom }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: row.modelData.off === 0 ? "Today, local time" : (row.modelData.tz >= 0 ? "+" : "") + row.modelData.tz + "h from UTC"; color: view.dimInk; font.pixelSize: 13 }
                    Label { text: row.modelData.city; font.pixelSize: 22 }
                }
                Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatTime(row.t, "HH:mm"); font.pixelSize: 44; font.weight: Font.Light }
            }
        }
    }

    // Alarms
    Column {
        objectName: "clockAlarms"
        visible: view.tab === "alarm"
        x: 20; y: 112; width: view.width - 40
        Repeater {
            model: view.alarms
            delegate: Item {
                id: alarm
                required property var modelData
                required property int index
                width: parent.width; height: 86
                Rectangle { width: parent.width; height: 1; color: "#2c2c2e"; anchors.bottom: parent.bottom }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: alarm.modelData.time; font.pixelSize: 48; font.weight: Font.Light; color: alarm.modelData.on ? view.ink : view.dimInk }
                    Label { text: alarm.modelData.label; font.pixelSize: 14; color: alarm.modelData.on ? view.ink : view.dimInk }
                }
                Rectangle {
                    objectName: "alarmSwitch" + alarm.index
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 51; height: 31; radius: 15.5
                    color: alarmColor.value
                    MotionColor { id: alarmColor; destination: alarm.modelData.on ? "#30d158" : "#39393d"; reducedMotion: view.reducedMotion }
                    Rectangle {
                        width: 27; height: 27; radius: 13.5; y: 2; color: "#ffffff"
                        x: alarmPosition.value
                        MotionFollow { id: alarmPosition; destination: alarm.modelData.on ? 22 : 2; reducedMotion: view.reducedMotion; response: 0.24; damping: 0.85 }
                    }
                    TapHandler { margin: 8; onTapped: view.toggleAlarm(alarm.index) }
                }
            }
        }
        Label { topPadding: 16; width: parent.width; wrapMode: Text.WordWrap; color: view.dimInk; font.pixelSize: 12
                text: "Alarms are a demo for this session: okemOS has no background wake-ups." }
    }

    // Stopwatch
    Item {
        objectName: "clockStopwatch"
        visible: view.tab === "stopwatch"
        x: 0; y: 100; width: view.width; height: view.height - 190
        Label {
            objectName: "stopwatchReadout"
            anchors.horizontalCenter: parent.horizontalCenter; y: 40
            text: view.fmtWatch(view.watchMs); font.pixelSize: 64; font.weight: Font.Light
            font.features: { "tnum": 1 }
        }
        RoundButton {
            objectName: "stopwatchLap"
            x: 20; y: 170
            text: view.watchRunning || view.watchMs === 0 ? "Lap" : "Reset"
            label: view.watchMs === 0 ? "#8e8e93" : "#ffffff"
            onClicked: if (view.watchMs > 0) view.watchLapOrReset()
        }
        RoundButton {
            objectName: "stopwatchStart"
            x: parent.width - 100; y: 170
            text: view.watchRunning ? "Stop" : "Start"
            tint: view.watchRunning ? "#3a1715" : "#0e2a14"
            label: view.watchRunning ? "#ff453a" : "#30d158"
            onClicked: view.watchToggle()
        }
        ListView {
            x: 20; y: 270; width: parent.width - 40; height: parent.height - 270
            clip: true
            model: view.laps
            delegate: Item {
                id: lap
                required property var modelData
                required property int index
                width: ListView.view.width; height: 44
                Rectangle { width: parent.width; height: 1; color: "#2c2c2e" }
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Lap " + (view.laps.length - lap.index) }
                Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: view.fmtWatch(lap.modelData); font.features: { "tnum": 1 } }
            }
        }
    }

    // Timer
    Item {
        objectName: "clockTimer"
        visible: view.tab === "timer"
        x: 0; y: 100; width: view.width; height: view.height - 190
        // Progress ring around the remaining time.
        Shape {
            id: ring
            anchors.horizontalCenter: parent.horizontalCenter; y: 10
            width: 250; height: 250
            visible: view.timerActive
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "#2c2c2e"; strokeWidth: 8; fillColor: "transparent"
                PathAngleArc { centerX: 125; centerY: 125; radiusX: 117; radiusY: 117; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: view.orange; strokeWidth: 8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 125; centerY: 125; radiusX: 117; radiusY: 117; startAngle: -90
                               sweepAngle: 360 * view.timerRemaining / Math.max(1, view.timerTotal) }
            }
        }
        Label {
            objectName: "timerReadout"
            anchors.horizontalCenter: parent.horizontalCenter; y: view.timerActive ? 100 : 40
            text: view.fmtTimer(view.timerRemaining); font.pixelSize: view.timerActive ? 52 : 64; font.weight: Font.Light
            font.features: { "tnum": 1 }
        }
        // Duration presets when idle.
        Row {
            visible: !view.timerActive
            anchors.horizontalCenter: parent.horizontalCenter; y: 140; spacing: 10
            Repeater {
                model: [1, 3, 5, 10, 15]
                delegate: Rectangle {
                    id: preset
                    required property int modelData
                    objectName: "timerPreset" + modelData
                    width: 56; height: 36; radius: 18
                    color: view.timerTotal === modelData * 60000 ? view.orange : "#2c2c2e"
                    Label { anchors.centerIn: parent; text: preset.modelData + "m"; font.weight: Font.Medium
                            color: view.timerTotal === preset.modelData * 60000 ? "#000000" : "#ffffff" }
                    TapHandler { margin: 4; onTapped: { view.timerTotal = preset.modelData * 60000; view.timerLeft = view.timerTotal } }
                }
            }
        }
        RoundButton {
            objectName: "timerCancel"
            x: 20; y: 280
            text: "Cancel"
            label: view.timerActive ? "#ffffff" : "#8e8e93"
            onClicked: view.timerCancel()
        }
        RoundButton {
            objectName: "timerStart"
            x: parent.width - 100; y: 280
            text: view.timerRunning ? "Pause" : view.timerActive ? "Resume" : "Start"
            tint: view.timerRunning ? "#3a2a0a" : "#0e2a14"
            label: view.timerRunning ? view.orange : "#30d158"
            onClicked: view.timerStartPause()
        }
    }

    // Tab bar
    Rectangle {
        anchors.bottom: parent.bottom; width: parent.width; height: 84
        color: "#121212"
        Rectangle { width: parent.width; height: 1; color: "#2c2c2e" }
        Row {
            x: 10; width: parent.width - 20; y: 8
            Repeater {
                model: [{ id: "world", name: "World Clock", sym: "clock" }, { id: "alarm", name: "Alarms", sym: "alarm" },
                        { id: "stopwatch", name: "Stopwatch", sym: "clock" }, { id: "timer", name: "Timers", sym: "alarm" }]
                delegate: Item {
                    id: tabItem
                    required property var modelData
                    objectName: "clockTab_" + modelData.id
                    width: parent.width / 4; height: 48
                    readonly property bool current: view.tab === modelData.id
                    SignalIcon { anchors.horizontalCenter: parent.horizontalCenter; width: 22; height: 22; symbol: tabItem.modelData.sym
                                 ink: tabItem.current ? view.orange : view.dimInk }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 27; text: tabItem.modelData.name; font.pixelSize: 10
                            color: tabItem.current ? view.orange : view.dimInk }
                    TapHandler { onTapped: view.tab = tabItem.modelData.id }
                }
            }
        }
    }
}
