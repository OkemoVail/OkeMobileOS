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
    function test_resumeDuringEntryPreservesLivePose() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); wait(70)
        const card = findChild(shell, "clockPage")
        const before = shell.renderedBounds(card)
        shell.resumeRecent("clock")
        const after = shell.renderedBounds(card)
        fuzzyCompare(after.x, before.x, 0.5); fuzzyCompare(after.y, before.y, 0.5)
        fuzzyCompare(after.width, before.width, 0.5); fuzzyCompare(after.height, before.height, 0.5)
        tryVerify(() => !shell.taskTransitionActive, 2000)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_homeExitDoesNotExpandAppFirst() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); tryVerify(() => !shell.taskTransitionActive, 2000)
        const before = shell.taskCardBounds("clock")
        shell.goHome()
        const card = findChild(shell, "clockPage")
        const after = shell.renderedBounds(card)
        fuzzyCompare(after.width, before.width, 0.5); fuzzyCompare(after.height, before.height, 0.5)
        verify(!shell.taskTransitionActive, "Home uses the icon-return path, not fullscreen task expansion")
        wait(70)
        verify(card.width < before.width, "App shrinks directly toward its icon")
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_dismissedCardFliesAwayWithoutFading() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); tryVerify(() => !shell.taskTransitionActive, 2000)
        const card = findChild(shell, "recentPreview_clock")
        const start = card.mapToItem(this, card.width / 2, card.height / 2)
        mousePress(this, start.x, start.y)
        for (let i = 1; i <= 8; ++i) mouseMove(this, start.x, start.y - i * 16, 20)
        mouseRelease(this, start.x, start.y - 128)
        verify(card.removing, "Card swipe commits dismissal, not Home return")
        compare(card.opacity, 1, "Dismissed card remains solid as it flies away")
        const y = card.y
        wait(50)
        verify(card.y < y, "Card continues upward after release")
        verify(shell.recentsOpen, "Dismissing a card does not exit the switcher")
        tryVerify(() => shell.recentApps.indexOf("clock") < 0, 2000)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_bottomSwipeExitsSwitcher_data() {
        return [{tag: "app", page: "clock"}, {tag: "home", page: "home"}]
    }
    function test_switcherHomeReturnKeepsOneOpaqueSurface() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); wait(500)
        const card = findChild(shell, "clockPage")
        const deck = findChild(shell, "recentsOverlay")
        const home = findChild(shell, "homePage")
        const thumbnail = findChild(shell, "recentPreview_clock")
        shell.goHome(); wait(60)
        compare(deck.opacity, 1, "Deck exits geometrically, never by crossfade")
        compare(home.opacity, 1, "The same Home surface stays opaque")
        compare(card.opacity, 1, "Returning app remains solid")
        verify(card.z > deck.z, "Live app retains foreground ownership after release")
        compare(thumbnail.opacity, 0, "No duplicate app thumbnail appears during return")
        const list = findChild(shell, "recentAppsList")
        fuzzyCompare(list.y, shell.height * 0.13, 0.5, "Deck does not move the focused app's reference pose")
        const other = findChild(shell, "recentTask_clock")
        verify(other.opacity < 1, "Deck fades separately from the solid live app")
        tryVerify(() => !shell.recentsActive, 2000)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_settledSwitcherHidesFullscreenApp() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); tryVerify(() => !shell.taskTransitionActive, 2000)
        const card = findChild(shell, "clockPage")
        verify(!card.visible, "Only the thumbnail may render once the live card lands")
        verify(findChild(shell, "homePage").visible)
        shell.goHome()
        verify(card.visible, "Return immediately restores the same live app")
        compare(card.opacity, 1)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_settingsThumbnailPreservesSurfaceColor() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("settings")
        shell.openRecents(); wait(100)
        const thumbnail = findChild(shell, "recentPreview_settings")
        compare(thumbnail.color, shell.motionFor("settings").host.surfaceColor,
                "Transparent content captures must retain the app's actual background")
        verify(!findChild(shell, "settingsPage").visible, "No fullscreen duplicate behind Settings thumbnail")
        shell.closeRecents(); shell.openPage("home")
    }
    function test_quitReleasesContentAndReopensFresh() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        const clock = findChild(shell, "clockView")
        clock.startTimer(5)
        shell.openRecents(); shell.removeRecent("clock"); wait(0)
        compare(shell.page, "home")
        compare(findChild(shell, "clockView"), null, "Quit destroys app-owned timer/view")
        verify(!shell.recentShots.clock, "Quit releases captured image")
        shell.openPage("clock"); wait(0)
        const reopened = findChild(shell, "clockView")
        verify(reopened !== null)
        verify(!reopened.timerActive, "Reopened app has fresh transient state")
        shell.closeRecents(); shell.openPage("home")
    }
    function test_homeRetainsAppAndQuitPreservesNotes() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        const clock = findChild(shell, "clockView")
        clock.startTimer(5); shell.goHome()
        compare(findChild(shell, "clockView"), clock)
        verify(clock.timerActive, "Ordinary Home navigation does not quit")
        shell.openPage("notes")
        shell.note = "Keep my note through app termination"
        shell.openRecents(); shell.removeRecent("notes"); wait(0)
        compare(findChild(shell, "noteEditor"), null)
        shell.closeRecents(); shell.openPage("notes"); wait(0)
        compare(findChild(shell, "noteEditor").text, shell.note)
        shell.openPage("home"); shell.removeRecent("clock")
    }
    function test_referenceStackOverlapsNeighborCards() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("calendar"); shell.openPage("weather"); shell.openPage("clock")
        shell.openRecents(); wait(100)
        const list = findChild(shell, "recentAppsList")
        const focused = findChild(shell, "recentTask_clock")
        const neighbor = findChild(shell, "recentTask_weather")
        verify(list.spacing < -focused.width * 0.45, "Neighbor cards overlap deeply like the supplied stack")
        verify(focused.z > neighbor.z, "Focused card renders in front of its neighbor")
        const focusBounds = shell.renderedBounds(focused)
        const neighborBounds = shell.renderedBounds(neighbor)
        fuzzyCompare(focusBounds.x + focusBounds.width / 2, shell.width / 2, 1, "Focused app is centered")
        verify(neighborBounds.x < focusBounds.x, "Previous apps sit to the left of the focused app")
        const preview = findChild(shell, "recentPreview_clock")
        verify(preview.height < shell.height * 0.72, "Stack leaves space above and below for Home depth")
        shell.closeRecents(); shell.openPage("home")
    }
    function test_bottomSwipeExitsSwitcher(data) {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage(data.page)
        shell.reducedMotion = false
        shell.openRecents(); wait(500)
        const start = shell.mapToItem(this, 180, 744)
        mousePress(this, start.x, start.y)
        for (let d = 20; d <= 160; d += 20) {
            const p = shell.mapToItem(this, 180, 744-d)
            mouseMove(this, p.x, p.y, 20)
        }
        if (data.page === "clock") verify(shell.taskTransitionActive, "Live app follows the bottom swipe")
        const end = shell.mapToItem(this, 180, 584)
        mouseRelease(this, end.x, end.y)
        compare(shell.page, "home", "Bottom swipe exits Recents to Home")
        verify(!shell.recentsOpen)
        verify(!shell.taskTransitionActive, "Release uses the app's icon-return springs")
        tryVerify(() => !shell.recentsActive, 2000)
        shell.reducedMotion = true; shell.closeRecents()
    }
    function test_bottomSwipeCanCancelInSwitcher() {
        shell.reducedMotion = true
        shell.closeRecents(); shell.openPage("home"); shell.openPage("clock")
        shell.reducedMotion = false
        shell.openRecents(); wait(500)
        const start = shell.mapToItem(this, 180, 744)
        mousePress(this, start.x, start.y)
        for (let d = 20; d <= 60; d += 20) {
            const p = shell.mapToItem(this, 180, 744-d); mouseMove(this, p.x, p.y, 20)
        }
        verify(shell.taskTransitionActive, "Bottom swipe owns the live card")
        const end = shell.mapToItem(this, 180, 724)
        mouseMove(this, end.x, end.y, 40); wait(120)
        mouseRelease(this, end.x, end.y)
        verify(shell.recentsOpen); compare(shell.page, "clock")
        verify(!shell.systemNavigationHeld)
        tryVerify(() => !shell.taskTransitionActive, 2000)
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
        const a = list.mapToItem(this, 90, list.height / 2)
        const b = list.mapToItem(this, 190, list.height / 2)
        mousePress(this, a.x, a.y)
        for (let i = 1; i <= 10; ++i) mouseMove(this, a.x + (b.x-a.x)*i/10, a.y, 20)
        mouseRelease(this, b.x, b.y)
        wait(500)
        const weather = findChild(shell, "recentPreview_weather")
        const w = weather.mapToItem(this, weather.width - 20, weather.height / 2)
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
