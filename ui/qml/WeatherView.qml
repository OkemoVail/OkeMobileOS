pragma ComponentBehavior: Bound
import QtQuick
import "AppStyle.js" as AppStyle

// Weather app (iOS layout). okemOS has no network service, so the forecast is
// generated demo data (stable for the day) and says so on screen.
Item {
    id: view
    property date now: new Date()
    property string typeface: "Noto Sans"
    property string city: "Demo City"
    // Deterministic demo weather: same numbers all day, varies by date/hour.
    function seed(n) { const x = Math.sin(n * 12.9898) * 43758.5453; return x - Math.floor(x) }
    readonly property int dayIndex: Math.floor(now.getTime() / 86400000)
    function tempAt(hour) {   // daily curve peaking mid-afternoon
        const base = 8 + Math.round(seed(dayIndex) * 10)
        return Math.round(base + 6 * Math.sin((hour - 9) / 24 * 2 * Math.PI))
    }
    function condition(n) { return ["sun", "cloud", "partly", "rain", "partly", "sun"][Math.floor(seed(n) * 6)] }
    function conditionName(c) { return ({ sun: "Sunny", cloud: "Cloudy", partly: "Partly Cloudy", rain: "Showers" })[c] }
    readonly property int temp: tempAt(now.getHours())
    readonly property string cond: condition(dayIndex)
    readonly property int high: Math.max.apply(null, [0, 3, 6, 9, 12, 15, 18, 21].map(h => tempAt(h)))
    readonly property int low: Math.min.apply(null, [0, 3, 6, 9, 12, 15, 18, 21].map(h => tempAt(h)))
    readonly property var hourly: {
        const hours = []
        for (let i = 0; i < 6; ++i) {
            const hour = (now.getHours() + i) % 24
            hours.push({ hour: hour, temp: tempAt(hour), cond: condition(dayIndex * 24 + hour) })
        }
        return hours
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: AppStyle.weatherTop(view.cond) }
            GradientStop { position: 1; color: AppStyle.weatherBottom(view.cond) }
        }
    }
    component Label: Text { color: "#ffffff"; font.family: view.typeface; font.pixelSize: 15 }
    component Glyph: WeatherGlyph {}

    Column {
        anchors.horizontalCenter: parent.horizontalCenter; y: 74; spacing: 0
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: view.city; font.pixelSize: 30 }
        Label { objectName: "weatherTemp"; anchors.horizontalCenter: parent.horizontalCenter; text: view.temp + "°"; font.pixelSize: 96; font.weight: Font.ExtraLight }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: view.conditionName(view.cond); font.pixelSize: 18; opacity: 0.9 }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "H:" + view.high + "°  L:" + view.low + "°"; font.pixelSize: 18 }
    }
    // Hourly card.
    Rectangle {
        x: 16; y: 300; width: parent.width - 32; height: 128; radius: 16; color: "#26000000"
        Label { x: 14; y: 10; text: "DEMO FORECAST · OFFLINE"; font.pixelSize: 11; opacity: 0.7; font.weight: Font.DemiBold }
        Rectangle { x: 14; y: 30; width: parent.width - 28; height: 1; color: "#33ffffff" }
        Row {
            x: 6; y: 40
            Repeater {
                model: 6
                delegate: Column {
                    id: hourCol
                    required property int index
                    readonly property int hour: (view.now.getHours() + index) % 24
                    width: (view.width - 44) / 6; spacing: 6
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: hourCol.index === 0 ? "Now" : (hourCol.hour < 10 ? "0" : "") + hourCol.hour; font.pixelSize: 13; font.weight: Font.Medium }
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; kind: view.condition(view.dayIndex * 24 + hourCol.hour); s: 24 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: view.tempAt(hourCol.hour) + "°"; font.pixelSize: 16 }
                }
            }
        }
    }
    // 7-day list.
    Rectangle {
        x: 16; y: 440; width: parent.width - 32; height: 250; radius: 16; color: "#26000000"
        Label { x: 14; y: 10; text: "7-DAY FORECAST"; font.pixelSize: 11; opacity: 0.7; font.weight: Font.DemiBold }
        Column {
            x: 14; y: 32; width: parent.width - 28
            Repeater {
                model: 7
                delegate: Item {
                    id: dayRow
                    required property int index
                    readonly property int lo: view.low - 2 + Math.round(view.seed(view.dayIndex + index) * 4)
                    readonly property int hi: lo + 6 + Math.round(view.seed(view.dayIndex + index + 50) * 5)
                    width: parent.width; height: 31
                    Rectangle { width: parent.width; height: 1; color: "#26ffffff" }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: dayRow.index === 0 ? "Today" : Qt.formatDate(new Date(view.now.getTime() + dayRow.index * 86400000), "ddd"); font.weight: Font.Medium }
                    Glyph { x: 80; anchors.verticalCenter: parent.verticalCenter; kind: view.condition(view.dayIndex + dayRow.index); s: 20 }
                    Label { x: 120; anchors.verticalCenter: parent.verticalCenter; text: dayRow.lo + "°"; opacity: 0.7 }
                    Rectangle {
                        x: 160; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 210; height: 4; radius: 2; color: "#33ffffff"
                        Rectangle { x: parent.width * (dayRow.lo - view.low + 2) / 20; width: parent.width * (dayRow.hi - dayRow.lo) / 20; height: 4; radius: 2
                                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#64d2ff" } GradientStop { position: 1; color: "#ffd60a" } } }
                    }
                    Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: dayRow.hi + "°" }
                }
            }
        }
    }
}
