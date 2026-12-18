pragma Singleton
import QtQuick

QtObject {
    id: engine
    property var subscribers: []
    readonly property int activeCount: subscribers.length
    property bool ticking: false
    property var frameStarts: []
    function subscribe(value) {
        frameStarts = frameStarts.filter(entry => entry.value !== value).concat([{value: value, time: Date.now()}])
        if (subscribers.indexOf(value) < 0) subscribers = subscribers.concat([value])
    }
    function frame(seconds) {
        if (ticking || !Number.isFinite(seconds) || seconds <= 0) return
        const now = Date.now()
        ticking = true
        const current = subscribers.map(value => ({ value: value, generation: value.generation }))
        try {
            for (const entry of current) {
                if (subscribers.indexOf(entry.value) < 0 || entry.value.generation !== entry.generation) continue
                // A newly started/retargeted spring cannot inherit time spent
                // idle or rendering before its current operation began.
                const start = frameStarts.find(item => item.value === entry.value)
                const elapsed = Math.min(seconds, Math.max(0, (now - (start ? start.time : now)) / 1000))
                if (start) start.time = now
                if (elapsed > 0) entry.value.advance(elapsed)
            }
        } finally { ticking = false }
    }
    function unsubscribe(value) {
        subscribers = subscribers.filter(function(item) { return item !== value })
        frameStarts = frameStarts.filter(entry => entry.value !== value)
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
        onTriggered: engine.frame(frameTime)
    }
}
