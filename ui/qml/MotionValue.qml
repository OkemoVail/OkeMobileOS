import QtQuick
import "MotionMath.js" as MathMotion

Item {
    id: motion
    visible: false
    property real value: 0
    property real target: 0
    property real velocity: 0
    property real response: 0.5
    property real damping: 0.88
    property real precision: 0.001
    property bool reducedMotion: false
    property bool running: false
    property bool paused: false
    property int generation: 0
    signal rested()
    onReducedMotionChanged: if (reducedMotion && (running || paused)) { jump(target); rested() }
    function go(to, initialVelocity, newResponse, newDamping) {
        const operation = ++generation
        paused = false
        if (newResponse !== undefined) response = newResponse
        if (newDamping !== undefined) damping = newDamping
        if (initialVelocity !== undefined && initialVelocity !== null) velocity = initialVelocity
        target = to
        if (reducedMotion || Math.abs(value - to) < precision && Math.abs(velocity) < precision * 10) {
            jump(to); rested(); return
        }
        running = true
        if (generation === operation && running) Sharpie.subscribe(motion)
    }
    function jump(to) {
        const operation = ++generation
        paused = false
        Sharpie.unsubscribe(motion)
        velocity = 0
        if (generation !== operation) return
        target = to
        if (generation !== operation) return
        value = to
        if (generation === operation) running = false
    }
    function stop() {
        const operation = ++generation
        paused = false
        Sharpie.unsubscribe(motion)
        velocity = 0
        if (generation === operation) running = false
    }
    function pause() {
        if (!running) return
        ++generation
        Sharpie.unsubscribe(motion)
        paused = true
        running = false
    }
    function resume() {
        if (!paused) return
        go(target)
    }
    function advance(seconds) {
        if (!running || !Number.isFinite(seconds) || seconds <= 0) return
        const next = MathMotion.step(value, target, velocity, response, damping, seconds)
        if (Math.abs(next.value - target) < precision && Math.abs(next.velocity) < precision * 10) {
            const operation = generation
            jump(target)
            if (generation === operation + 1 && !running) rested()
        } else { velocity = next.velocity; value = next.value }
    }
    Component.onDestruction: Sharpie.unsubscribe(motion)
}
