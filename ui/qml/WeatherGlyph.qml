pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: g
    property string kind: "sun"
    property real s: 24
    width: s; height: s
    Rectangle {
        visible: g.kind !== "cloud" && g.kind !== "rain"
        x: g.kind === "partly" ? 0 : g.s * 0.15
        y: g.kind === "partly" ? 0 : g.s * 0.15
        width: g.s * (g.kind === "partly" ? 0.6 : 0.7); height: width
        radius: width / 2; color: "#ffd60a"
    }
    Rectangle {
        visible: g.kind !== "sun"
        x: g.s * 0.12; y: g.s * 0.42; width: g.s * 0.8; height: g.s * 0.36
        radius: height / 2; color: "#ffffff"
    }
    Rectangle {
        visible: g.kind !== "sun"
        x: g.s * 0.3; y: g.s * 0.24; width: g.s * 0.42; height: width
        radius: width / 2; color: "#ffffff"
    }
    Repeater {
        model: g.kind === "rain" ? 3 : 0
        delegate: Rectangle {
            required property int index
            x: g.s * (0.25 + 0.2 * index); y: g.s * 0.82
            width: 2; height: g.s * 0.16; radius: 1; color: "#64d2ff"
        }
    }
}
