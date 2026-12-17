import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: window
    property real windowScale: 1
    property string startPage: "lock"
    property url wallpaperSource
    property real wallpaperFocus: 0.5
    property var iconOverrides: ({})
    visible: true
    width: Math.round(360 * windowScale)
    height: Math.round(760 * windowScale)
    minimumWidth: 180
    minimumHeight: 380
    title: "okemOS · native shell prototype"
    color: "#000000"
    Shell {
        id: shell
        width: 360
        height: 760
        scale: Math.min(window.width / width, window.height / height)
        transformOrigin: Item.TopLeft
        x: (window.width - width * scale) / 2
        y: (window.height - height * scale) / 2
        page: window.startPage
        wallpaperSource: window.wallpaperSource
        wallpaperFocus: window.wallpaperFocus
        iconOverrides: window.iconOverrides
    }
    // The simulated display is a full rectangle, without a phone-corner mask.
}
