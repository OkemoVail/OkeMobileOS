import QtQuick
import QtQuick.Shapes
import "assets/icons/icon-shape.js" as IconShape

// Stable artwork texture and live overlays shared by every icon presentation.
// Raster resolution stays fixed during a transition: scaling never reloads SVGs.
Item {
    id: surface
    property string app
    property url source
    property real size: 62
    property real dim: 0
    property date now: new Date()
    property string typeface: "Satoshi"
    property int rasterSize: 1024
    readonly property alias artwork: artwork
    width: size
    height: size

    Image {
        id: artwork
        objectName: "iconArtwork"
        anchors.fill: parent
        source: surface.source
        sourceSize: Qt.size(surface.rasterSize, surface.rasterSize)
        cache: true
        asynchronous: false
        smooth: true
        mipmap: true
    }
    Item {
        visible: surface.app === "calendar"
        anchors.fill: parent
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.1
            text: Qt.formatDate(surface.now, "ddd").toUpperCase()
            color: "#ff3b30"
            font.family: surface.typeface
            font.pixelSize: Math.max(6, parent.height * 0.17)
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.22
            text: surface.now.getDate()
            color: "#1c1c1e"
            font.family: surface.typeface
            font.pixelSize: parent.height * 0.58
            font.weight: Font.Light
        }
    }
    Shape {
        anchors.fill: parent
        visible: surface.dim > 0
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            scale: Qt.size(surface.width, surface.height)
            fillColor: Qt.rgba(0, 0, 0, 0.32 * surface.dim)
            PathSvg { path: IconShape.path }
        }
    }
}
