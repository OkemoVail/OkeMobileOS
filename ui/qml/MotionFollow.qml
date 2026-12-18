import QtQuick

MotionValue {
    id: follow
    property real destination: 0
    property bool animated: true
    property bool ready: false
    onDestinationChanged: if (ready) animated ? go(destination) : jump(destination)
    onAnimatedChanged: if (!animated) jump(destination)
    Component.onCompleted: { jump(destination); ready = true }
}
