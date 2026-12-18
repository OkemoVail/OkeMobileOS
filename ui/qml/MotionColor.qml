import QtQuick

QtObject {
    id: colorMotion
    property color destination: "transparent"
    property color source: destination
    property color targetColor: destination
    property bool reducedMotion: false
    property bool ready: false
    readonly property color value: Qt.rgba(source.r + (targetColor.r - source.r) * progress.value,
                                          source.g + (targetColor.g - source.g) * progress.value,
                                          source.b + (targetColor.b - source.b) * progress.value,
                                          source.a + (targetColor.a - source.a) * progress.value)
    property MotionValue progress: MotionValue { value: 1; target: 1; response: 0.18; damping: 1; reducedMotion: colorMotion.reducedMotion }
    onDestinationChanged: if (ready) { const current = value; source = current; targetColor = destination; progress.jump(0); progress.go(1) }
    Component.onCompleted: { source = destination; targetColor = destination; ready = true }
}
