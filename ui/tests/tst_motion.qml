import QtQuick
import QtTest
import "../qml"

TestCase {
    name: "SharedMotion"
    when: windowShown
    width: 360; height: 760
    Component { id: scalar; MotionValue {} }
    Component { id: follower; MotionFollow {} }
    Component { id: colorFollower; MotionColor {} }
    Component { id: calendar; CalendarView {} }
    function cleanup() { compare(Sharpie.activeCount, 0) }
    function test_idleRetargetAndStop() {
        const m = scalar.createObject(this)
        compare(Sharpie.activeCount, 0)
        m.go(1, 2, 0.4, 1)
        compare(Sharpie.activeCount, 1)
        m.advance(0.02)
        const x = m.value, v = m.velocity
        m.go(0, undefined, 0.4, 1)
        compare(m.value, x); compare(m.velocity, v)
        m.stop(); compare(Sharpie.activeCount, 0)
        m.destroy(); wait(0)
    }
    function test_pauseResumePreservesMomentum() {
        const m = scalar.createObject(this)
        m.go(1, 2, 0.4, 1); Sharpie.tick(0.04)
        const x = m.value, v = m.velocity
        m.pause()
        compare(m.value, x); compare(m.velocity, v); compare(Sharpie.activeCount, 0)
        Sharpie.tick(0.5); compare(m.value, x)
        m.resume()
        compare(m.value, x); compare(m.velocity, v); verify(m.running)
        Sharpie.tick(0.02); verify(m.value > x)
        m.destroy(); wait(0)
    }
    function test_retargetPausedAnimationKeepsPose() {
        const m = scalar.createObject(this)
        m.go(1, 2, 0.4, 1); Sharpie.tick(0.04)
        const x = m.value, v = m.velocity
        m.pause(); m.go(-1)
        compare(m.value, x); compare(m.velocity, v); compare(m.target, -1)
        verify(m.running); verify(!m.paused)
        m.destroy(); wait(0)
    }
    function test_newMotionDoesNotInheritIdleFrameTime() {
        const m = scalar.createObject(this)
        m.go(1, 0, 0.4, 1)
        Sharpie.frame(2)
        verify(m.value < 0.1, "New spring must not consume the preceding idle interval")
        verify(m.running)
        m.destroy(); wait(0)
    }
    function test_sharedElapsedAndDestruction() {
        const a = scalar.createObject(this), b = scalar.createObject(this)
        a.go(1, 0, 0.4, 1); b.go(1, 0, 0.4, 1)
        Sharpie.tick(0.08)
        fuzzyCompare(a.value, b.value, 0.000001)
        verify(a.value > 0)
        a.destroy(); b.destroy(); wait(0)
        compare(Sharpie.activeCount, 0)
    }
    function test_reducedMotionAndFollower() {
        const m = follower.createObject(this, { destination: 3 })
        compare(m.value, 3)
        m.destination = 8
        verify(m.running)
        m.reducedMotion = true
        compare(m.value, 8); verify(!m.running)
        m.destination = 12; compare(m.value, 12)
        m.destroy(); wait(0)
    }
    function test_tickRemovalIsSafe() {
        const a = scalar.createObject(this), b = scalar.createObject(this)
        a.go(1); b.go(1)
        a.rested.connect(function() { b.stop() })
        Sharpie.tick(5)
        compare(Sharpie.activeCount, 0)
        a.destroy(); b.destroy(); wait(0)
    }
    function test_colorRetargetPreservesVisibleColor() {
        const m = colorFollower.createObject(this, { destination: "red" })
        m.destination = "blue"
        compare(m.value, Qt.rgba(1, 0, 0, 1))
        Sharpie.tick(0.03)
        const current = m.value
        m.destination = "green"
        compare(m.value, current)
        m.reducedMotion = true
        compare(m.value, Qt.rgba(0, 0.5019607843137255, 0, 1))
        m.destroy(); wait(0)
    }
    function test_calendarUsesSharedClockAndReducedMotion() {
        const view = calendar.createObject(this, { width: 360, height: 760 })
        view.shiftMonth(1)
        verify(Sharpie.activeCount > 0)
        view.reducedMotion = true
        compare(Sharpie.activeCount, 0)
        view.shiftMonth(-1)
        compare(Sharpie.activeCount, 0)
        view.destroy(); wait(0)
    }
    function test_completionRetargetWins() {
        const m = scalar.createObject(this)
        let restarted = false
        m.runningChanged.connect(function() {
            if (!m.running && !restarted) { restarted = true; m.go(2, 0) }
        })
        m.go(1, 0)
        Sharpie.tick(5)
        compare(m.target, 2); verify(m.running); compare(Sharpie.activeCount, 1)
        m.destroy(); wait(0)
    }
    function test_activationStopDoesNotLeak() {
        const m = scalar.createObject(this)
        m.runningChanged.connect(function() { if (m.running) m.stop() })
        m.go(1)
        verify(!m.running); compare(Sharpie.activeCount, 0)
        m.destroy(); wait(0)
    }
    function test_retargetDuringTickDefersNewMotion() {
        const a = scalar.createObject(this), b = scalar.createObject(this)
        a.go(1); b.go(1)
        a.valueChanged.connect(function() { b.go(2) })
        Sharpie.tick(0.02)
        compare(b.value, 0)
        a.destroy(); b.destroy(); wait(0)
    }
}
