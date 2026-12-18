import QtQuick
import QtTest
import "../qml"

// Fit the whole logical display in the test window; gesture coordinates must
// remain reachable on real desktop runners, not just the offscreen backend.
TestCase {
    name: "MobileRecents"
    visible: true
    when: windowShown
    width: 360; height: 600
    Shell { id: shell; width: 360; height: 760; scale: 600 / 760; transformOrigin: Item.TopLeft; allowTerminal: false }
    function test_swipeAndHold_data() {
        return [{tag: "app", page: "clock"}, {tag: "home", page: "home"}]
    }
    function test_sameContactCanReverseToApp() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        const start = shell.mapToItem(this, 180, 744)
        mousePress(this, start.x, start.y)
        for (let d = 20; d <= 140; d += 20) {
            const p = shell.mapToItem(this, 180, 744-d); mouseMove(this, p.x, p.y, 20)
        }
        const stop = shell.mapToItem(this, 181, 605)
        mouseMove(this, stop.x, stop.y, 40)
        tryVerify(() => shell.recentsOpen, 500)
        verify(shell.systemNavigationHeld)
        for (let d = 120; d >= 20; d -= 20) {
            const p = shell.mapToItem(this, 180, 744-d); mouseMove(this, p.x, p.y, 20)
        }
        const end = shell.mapToItem(this, 180, 724)
        mouseRelease(this, end.x, end.y)
        compare(shell.recentsOpen, false, "Reversing the same contact returns to the app")
        compare(shell.page, "clock")
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_liveCardPreservesSwipePose() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 120
        const card = findChild(shell, "clockPage")
        const before = shell.renderedBounds(card)
        const bx = before.x, by = before.y, bw = before.width, bh = before.height
        shell.openRecents()
        const after = shell.renderedBounds(card)
        fuzzyCompare(after.x, bx, 0.5); fuzzyCompare(after.y, by, 0.5)
        fuzzyCompare(after.width, bw, 0.5); fuzzyCompare(after.height, bh, 0.5)
        verify(card.taskTransition, "Live app owns the opening transition")
        verify(card.z > findChild(shell, "recentsOverlay").z)
        tryVerify(() => !shell.taskTransitionActive, 2000)
        shell.resumeRecent("clock")
        verify(card.taskTransition, "Resume expands the live app, not an overlay fade")
        tryVerify(() => !shell.taskTransitionActive, 2000)
        fuzzyCompare(card.width, shell.width, 0.5)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_browseAndResumeWithRealTouches() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("weather")
        wait(80)
        shell.openPage("clock"); wait(80)
        shell.reducedMotion = false
        shell.openRecents()
        wait(100)
        const preview = findChild(shell, "recentPreview_clock")
        const p = preview.mapToItem(this, preview.width / 2, preview.height / 2)
        mouseClick(this, p.x, p.y)
        verify(!shell.recentsOpen, "Tapping the active card during entry resumes immediately")
        tryVerify(() => !shell.taskTransitionActive, 2000)
        shell.openRecents()
        tryVerify(() => !shell.taskTransitionActive, 2000)
        const list = findChild(shell, "recentAppsList")
        const a = list.mapToItem(this, 270, list.height / 2)
        const b = list.mapToItem(this, 50, list.height / 2)
        mousePress(this, a.x, a.y)
        for (let i = 1; i <= 10; ++i) mouseMove(this, a.x + (b.x-a.x)*i/10, a.y, 20)
        mouseRelease(this, b.x, b.y)
        wait(500)
        const weather = findChild(shell, "recentPreview_weather")
        const w = weather.mapToItem(this, weather.width / 2, weather.height / 2)
        mouseClick(this, w.x, w.y)
        compare(shell.page, "weather", "Horizontal browsing selects another retained app")
        verify(!shell.recentsOpen)
        tryVerify(() => !shell.taskTransitionActive, 2000)
        shell.openRecents()
        tryVerify(() => !shell.taskTransitionActive, 2000)
        const card = findChild(shell, "recentPreview_weather")
        const top = card.mapToItem(this, card.width / 2, card.height / 2)
        mousePress(this, top.x, top.y)
        for (let i = 1; i <= 8; ++i) mouseMove(this, top.x, top.y - i * 16, 20)
        mouseRelease(this, top.x, top.y - 128)
        verify(shell.recentApps.indexOf("weather") >= 0, "Committed dismissal retains its card for fly-out")
        tryVerify(() => shell.recentApps.indexOf("weather") < 0, 2000, "Fly-out then removes the selected card")
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_swipeAndHold(data) {
        shell.reducedMotion = true
        shell.closeRecents(); shell.closeLauncher(); shell.openPage("home"); shell.openPage(data.page)
        shell.reducedMotion = false
        const start = shell.mapToItem(this, 180, 744)
        mousePress(this, start.x, start.y)
        for (let d = 20; d <= 120; d += 20) {
            const p = shell.mapToItem(this, 180, 744 - d)
            mouseMove(this, p.x, p.y, 20)
        }
        // A real finger never stops producing tiny motion samples.
        for (let i = 0; i < 10; ++i) {
            const p = shell.mapToItem(this, 180 + (i % 2), 624 + (i % 2))
            mouseMove(this, p.x, p.y, 40)
        }
        verify(shell.recentsOpen, "Recents opens while holding from " + data.page)
        verify(shell.systemNavigationHeld, "Original contact still owns navigation")
        for (let x = 184; x <= 216; x += 4) {
            const p = shell.mapToItem(this, x, 624)
            mouseMove(this, p.x, p.y, 20)
        }
        verify(shell.recentsDeckShift > 8, "Whole deck follows the held contact laterally")
        const end = shell.mapToItem(this, 216, 624)
        mouseRelease(this, end.x, end.y)
        verify(shell.recentsOpen, "Release does not dismiss Recents")
        compare(shell.systemNavigationHeld, false)
        tryVerify(() => Math.abs(shell.recentsDeckShift) < 0.5, 2000, "Deck settles after release")
        shell.reducedMotion = true; shell.closeRecents()
    }
}
