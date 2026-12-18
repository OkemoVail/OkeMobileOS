pragma Singleton
import QtQuick

QtObject {
    id: engine
    property var subscribers: []
    readonly property int activeCount: subscribers.length
    property bool ticking: false
    function subscribe(value) {
        if (subscribers.indexOf(value) < 0) subscribers = subscribers.concat([value])
    }
    function unsubscribe(value) {
        subscribers = subscribers.filter(function(item) { return item !== value })
    }
    function tick(seconds) {
        if (ticking || !Number.isFinite(seconds) || seconds <= 0) return
        ticking = true
        const current = subscribers.map(value => ({ value: value, generation: value.generation }))
        try {
            for (const entry of current)
                if (subscribers.indexOf(entry.value) >= 0 && entry.value.generation === entry.generation)
                    entry.value.advance(seconds)
        } finally { ticking = false }
    }
    property FrameAnimation clock: FrameAnimation {
        running: engine.activeCount > 0
        onTriggered: engine.tick(frameTime)
    }
}
