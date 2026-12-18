import QtQuick

QtObject {
    id: pulse
    property bool active: false
    property int generation: 0
    signal frame(real seconds)
    function advance(seconds) { frame(seconds) }
    onActiveChanged: { ++generation; active ? Sharpie.subscribe(pulse) : Sharpie.unsubscribe(pulse) }
    Component.onCompleted: if (active) Sharpie.subscribe(pulse)
    Component.onDestruction: Sharpie.unsubscribe(pulse)
}
