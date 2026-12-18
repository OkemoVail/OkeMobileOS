import QtQuick
import QtTest
import "../qml"

TestCase {
    id: test
    name: "NativeShell"
    when: windowShown
    visible: true
    width: 360; height: 760
    Shell { id: shell; anchors.fill: parent }
    function init() {
        shell.reducedMotion = true
        findChild(shell, "lockAppearancePanel").close()
        shell.page = "lock"
        shell.endGesture()
        shell.widgetReturn = ({})
        shell.launchTile = null
        for (const app of shell.appPages) shell.motionFor(app).settle()
        shell.largeText = false
        shell.wifiDemo = false
        shell.bluetoothDemo = false
        shell.quietDemo = false
        shell.soundDemo = true
        shell.accent = "#86dfed"
        shell.lockWallpaper = "mist"
        shell.brightnessDemo = 0.65
        // Never spawn a real shell process from the test runner.
        shell.allowTerminal = false
        shell.closeRecents()
        shell.recentApps = []
        shell.recentShots = ({})
        shell.wallpaperSource = ""
        shell.wallpaperBroken = false
        shell.homeEditing = false
        shell.homeOrder = ["w:clock", "w:calendar", "clock", "calendar", "weather", "about", "w:weather"]
        shell.hideQuickActions()
    }
    function click(name) {
        const control = findChild(shell, name)
        verify(control !== null, name + " exists")
        verify(control.visible, name + " is visible")
        verify(control.width >= 44 && control.height >= 44, name + " has a 44+ logical target")
        waitForPolish(control)
        mouseClick(control, control.width / 2, control.height / 2)
        wait(10)
    }
    function unlock() { click("unlockButton"); compare(shell.page, "home") }
    function settled(name) {
        const motion = findChild(shell, name + "Motion")
        tryCompare(motion, "running", false, 2000)
        compare(motion.progress, shell.page === name ? 1 : 0)
        if (shell.page === name) { compare(motion.offset, 0); compare(motion.zoom, 1) }
    }
    function test_motionDefault() {
        const fresh = Qt.createQmlObject('import "../qml"; Shell {}', test)
        compare(fresh.reducedMotion, false)
        fresh.destroy()
    }
    function test_recentAppsRetainStateAndOrder() {
        unlock()
        shell.openPage("notes")
        shell.note = "Retained across app switching"
        shell.openPage("clock")
        shell.openPage("notes")
        compare(shell.recentApps.join(","), "notes,clock", "History is deduplicated and most recent first")
        shell.openRecents()
        verify(findChild(shell, "recentsOverlay").visible)
        verify(!findChild(shell, "notesPage").enabled, "Background app cannot receive task-switcher taps")
        shell.resumeRecent("clock")
        compare(shell.page, "clock")
        shell.resumeRecent("notes")
        compare(shell.note, "Retained across app switching")
        shell.openRecents()
        shell.removeRecent("clock")
        compare(shell.recentApps.join(","), "notes")
        shell.goBack()
        compare(shell.recentsOpen, false)
        compare(shell.page, "notes", "Back dismisses the switcher without leaving the app")
        shell.goHome()
        shell.note = ""
    }
    function test_recentsEmptyAndHomeExit() {
        unlock()
        shell.openRecents()
        verify(findChild(shell, "recentsOverlay").visible, "Empty switcher has a way out")
        findChild(shell, "recentsHome").clicked()
        compare(shell.page, "home")
        compare(shell.recentsActive, false)
    }
    function test_fastWidgetExitKeepsVisibleCanvas_data() {
        return [{tag: "weather", app: "weather"}, {tag: "clock", app: "clock"}]
    }
    function test_fastWidgetExitKeepsVisibleCanvas(data) {
        unlock(); shell.reducedMotion = false
        const widget = findChild(shell, "homeWidget_" + data.app)
        shell.launchFrom(data.app, widget); settled(data.app)
        const m = shell.motionFor(data.app)
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 140
        shell.commitGesture(3000, 0)
        let minW = 999, minH = 999, previousWidth = m.cardRect.width
        const deadline = Date.now() + 2500
        while (m.running && Date.now() < deadline) {
            minW = Math.min(minW, m.cardRect.width)
            minH = Math.min(minH, m.cardRect.height)
            verify(m.cardRect.width <= previousWidth + 0.5, "Widget size never rebounds into a snap")
            verify(m.cardRect.width >= m.launchSize.width - 0.5, "Widget does not undershoot its slot")
            previousWidth = m.cardRect.width
            verify(m.cardOpacity > 0.99, "Closing widget retains its opaque owner")
            wait(8)
        }
        verify(minW >= m.launchSize.width * 0.85 && minH >= m.launchSize.height * 0.85,
               "Fast exit must not collapse the widget canvas: " + minW + "x" + minH + " target " + m.launchSize.width + "x" + m.launchSize.height)
        settled(data.app); settled("home")
    }
    function test_externalIconPackIsOptional() {
        shell.iconOverrides = ({notes: Qt.resolvedUrl("../qml/assets/mountain-mist.svg")})
        verify(shell.iconSource("notes").toString().endsWith("mountain-mist.svg"))
        verify(shell.iconSource("clock").toString().endsWith("clock.svg"))
        compare(shell.iconSource("unknown"), "")
        shell.iconOverrides = ({})
    }
    function test_searchUsesOneFieldAndTappedLaunchSource() {
        unlock(); shell.reducedMotion = false
        const field = findChild(shell, "launcherField")
        verify(field.visible && field.parent.visible, "Same search field exists on Home")
        compare(field.parent.border.width, 0, "Search glass has no outline")
        const dock = findChild(shell, "homeDock")
        const dockBounds = shell.renderedBounds(dock)
        verify(field.parent.y > shell.height / 2, "Home search stays in the lower screen")
        fuzzyCompare(field.parent.y + field.parent.height, dockBounds.y - 12, 1,
                     "Home search pill sits just above the dock")
        shell.openLauncher("search"); wait(80)
        compare(findChild(shell, "launcherField"), field)
        const before = field.parent.y
        shell.closeLauncher()
        fuzzyCompare(field.parent.y, before, 0.5, "Reversal does not recreate or jump the search field")
        shell.openLauncher("search"); tryCompare(shell, "launcherReveal", 1, 2000)
        compare(field.parent.border.width, 0, "Expanded search stays borderless")
        const icon = findChild(shell, "searchSuggestionIcon_clock")
        verify(icon !== null)
        const r = shell.renderedBounds(icon)
        shell.launchFromLauncher("clock", icon)
        const m = shell.motionFor("clock")
        compare(m.session.face, icon, "Tapped suggestion owns launch visual")
        fuzzyCompare(m.cardRect.width, r.width, 0.5, "Capture actual suggestion width")
        settled("clock")
    }
    function test_satoshiFontIsBundled() {
        const font = findChild(shell, "uiFontLoader")
        tryCompare(font, "status", FontLoader.Ready)
        verify(shell.typeface.indexOf("Satoshi") >= 0, "UI uses bundled Satoshi")
    }
    function test_searchSurfaceNeverDisappearsDuringHandoff() {
        unlock(); shell.reducedMotion = false
        const bar = findChild(shell, "launcherBar")
        const field = findChild(shell, "launcherField")
        shell.openLauncher("search")
        verify(bar.visible && bar.opacity > 0.95, "Opening starts with the existing visible Home pill")
        wait(100)
        shell.closeLauncher()
        wait(40)
        shell.openLauncher("search")
        compare(findChild(shell, "launcherField"), field, "Interruption retains the same field")
        tryCompare(shell, "launcherReveal", 1, 2000)
        shell.closeLauncher()
        const deadline = Date.now() + 2000
        while (shell.launcherMode !== "" && Date.now() < deadline) {
            verify(bar.visible && bar.opacity > 0.95, "Closing morphs into Home without fading away: " + bar.opacity)
            wait(8)
        }
        compare(shell.launcherMode, "")
        verify(bar.visible && bar.opacity > 0.95, "Settling does not reappear from zero opacity")
    }
    function test_launcherBlocksHomeClickThrough() {
        unlock()
        shell.openLauncher("search")
        const widget = findChild(shell, "homeWidget_weather")
        const p = widget.mapToItem(shell, widget.width / 2, widget.height / 2)
        mouseClick(shell, p.x, p.y)
        compare(shell.page, "home", "Tapping Search backdrop must not launch the underlying widget")
        shell.openLauncher("search")
        shell.reducedMotion = false
        shell.closeLauncher()
        wait(50)
        verify(shell.launcherMode !== "", "Dismissal remains in flight")
        const closingPoint = widget.mapToItem(shell, widget.width / 2, widget.height / 2)
        mouseClick(shell, closingPoint.x, closingPoint.y)
        compare(shell.page, "home", "Dismissal must retain modal touch ownership until settled")
        shell.reducedMotion = true
        shell.closeLauncher()
    }
    function test_searchTouchKeyboardAndWeatherSummary() {
        unlock()
        const weather = findChild(shell, "homeWidget_weather")
        verify(weather !== null)
        verify(findChild(weather, "weatherWidgetCity").text.length > 0)
        verify(findChild(weather, "weatherWidgetCondition").text.length > 0)
        verify(findChild(weather, "weatherWidgetConditionIcon").visible)
        shell.openLauncher("search")
        const keyboard = findChild(shell, "searchKeyboard")
        verify(keyboard !== null && keyboard.visible)
        findChild(shell, "searchKey_c").clicked(); findChild(shell, "searchKey_l").clicked()
        compare(shell.launcherQuery, "cl")
        findChild(shell, "searchKey_backspace").clicked(); compare(shell.launcherQuery, "c")
        shell.closeLauncher(); compare(shell.launcherMode, "")
    }
    function test_cornerMaskHasTransparentCorners() {
        unlock(); click("clockApp"); shell.goHome()
        const mask = findChild(shell, "clockCardMask")
        const originalParent = mask.parent
        const stage = Qt.createQmlObject('import QtQuick; Rectangle { width: 62; height: 62; color: "black"; z: 100 }', test)
        mask.parent = stage
        mask.visible = true
        wait(20)
        const image = grabImage(stage)
        compare(image.red(0, 0), 0, "Rounded corner exposes black backdrop, not opaque white mask")
        verify(image.red(31, 31) > 250, "Mask interior stays opaque")
        mask.visible = false
        mask.parent = originalParent
        stage.destroy()
    }
    function test_cornerRadiusNeverAmplifiesOnRepeatedLaunch() {
        unlock(); shell.reducedMotion = false
        for (let round = 0; round < 3; ++round) {
            shell.launchFrom("calendar", findChild(shell, "homeWidget_calendar"))
            const m = shell.motionFor("calendar")
            const deadline = Date.now() + 2500
            while (m.running && Date.now() < deadline) {
                verify(m.cardRadius <= 23, "Launch radius must never amplify into a capsule: " + m.cardRadius)
                wait(4)
            }
            settled("calendar")
            shell.goHome(); settled("calendar"); settled("home")
        }
    }
    function test_widgetRevealIsQuickAndUndistorted() {
        unlock(); shell.reducedMotion = false
        const widget = findChild(shell, "homeWidget_clock")
        shell.launchFrom("clock", widget)
        const card = findChild(shell, "clockPage")
        const face = findChild(shell, "clockWidgetFace")
        const deadline = Date.now() + 2000
        while (card.surfaceProgress < 0.55 && Date.now() < deadline) wait(4)
        verify(card.surfaceProgress >= 0.55 && card.surfaceProgress < 0.9, "Sample widget handoff")
        compare(card.fill, 1, "Widget handoff finishes before fullscreen")
        fuzzyCompare(face.width / face.height, widget.width / widget.height, 0.001, "Widget aspect ratio is preserved")
        compare(face.parent, findChild(shell, "clockBody"), "Widget artwork shares the card clipping mask")
        settled("clock")
        shell.goHome(); wait(100)
        fuzzyCompare(face.width / face.height, widget.width / widget.height, 0.001, "Return does not stretch widget")
        settled("clock"); settled("home")
    }
    function test_widgetCanvasIsNotCropped_data() {
        return [{ tag: "landscape", app: "weather" },
                { tag: "square", app: "clock" },
                { tag: "calendar", app: "calendar" }]
    }
    function test_widgetCanvasIsNotCropped(data) {
        unlock(); shell.reducedMotion = false
        const widget = findChild(shell, "homeWidget_" + data.app)
        shell.launchFrom(data.app, widget)
        const card = findChild(shell, data.app + "Page"), m = card.motion
        const face = findChild(shell, data.app + "WidgetFace")
        const content = findChild(shell, data.app + "Content")
        // Freeze real geometry controllers, then sample both directions without
        // wall-clock races. Springs 8/9 are the shared width/height channels.
        for (let s of m.springs) s.stop()
        for (let p of [0, 0.12, 0.3, 0.6, 1, 0.6, 0.3, 0.12, 0]) {
            m.springs[8].jump(m.launchSize.width + (shell.width - m.launchSize.width) * p)
            m.springs[9].jump(m.launchSize.height + (shell.height - m.launchSize.height) * p)
            verify(face.width <= card.width + 0.5 && face.height <= card.height + 0.5,
                   "Entire widget remains visible at progress " + p)
            fuzzyCompare(face.width / face.height, widget.width / widget.height, 0.001,
                         "Widget content is not stretched")
            verify(content.width * content.scale >= card.width - 0.5
                   && content.height * content.scale >= card.height - 0.5,
                   "App content fills the card without empty bands")
            if (p === 0.3) verify(card.fill > 0 && card.fill < 0.9,
                                  "Large widget handoff does not finish abruptly")
            if (p === 0) compare(card.faceOpacity, 1, "Landing restores the complete widget")
        }
        shell.reducedMotion = true
        shell.goHome()
    }
    function test_fluidMotionUsesQuietSpringsAndRealElapsedTime() {
        compare(shell.springSmooth.damping, 1)
        compare(shell.springSnappy.damping, 1)
        compare(shell.springLaunch.damping, 1)
        compare(shell.springClose.damping, 1)
        compare(shell.highVelocityFactor(0), 0)
        compare(shell.highVelocityFactor(600), 0)
        verify(shell.highVelocityFactor(2400) > 0.8)
        compare(shell.animationDelta(0.12), 0.12)
        compare(shell.animationDelta(-0.01), 0)
        compare(shell.animationDelta(NaN), 0)
        shell.fromPage = "clock"
        shell.gestureCommit = "home"
        const home = shell.motionSpec({ name: "home", shown: true, covered: false })
        compare(home.stagger, false)
    }
    function renderedRect(item) {
        const a = item.mapToItem(shell, 0, 0), b = item.mapToItem(shell, item.width, item.height)
        return Qt.rect(a.x, a.y, b.x - a.x, b.y - a.y)
    }
    function test_launchDirectionMirrorsSource_data() {
        return [{ tag: "top-left", x: 50, y: 90 },
                { tag: "bottom-right", x: 310, y: 670 },
                { tag: "center", x: 180, y: 380 }]
    }
    function test_launchDirectionMirrorsSource(data) {
        unlock(); shell.reducedMotion = false
        shell.openPage("clock", Qt.point(data.x, data.y))
        const m = shell.motionFor("clock")
        wait(60)
        const c = m.screenCentre
        const p = m.morphPos
        verify(p > 0 && p < 1, "Directional launch is in flight")
        const r = m.cardRect
        const expectedX = Math.max(r.width / 2, Math.min(360 - r.width / 2, data.x + (180 - data.x) * p))
        const expectedY = Math.max(r.height / 2, Math.min(760 - r.height / 2, data.y + (380 - data.y) * p))
        verify(Math.abs(c.x - expectedX) < 4, "X follows source direction within display")
        verify(Math.abs(c.y - expectedY) < 4, "Y follows source direction within display")
        verify(p > m.morph + 0.025, "Inward travel leads growth, matching the iOS 18 reference")
        verify(r.y >= -0.5 && r.x >= -0.5 && r.x + r.width <= 360.5 && r.y + r.height <= 760.5,
               "Natural trajectory stays inside display")
        settled("clock")
    }
    function test_reviewFreshAnimatedNonIconClose() {
        const fresh = Qt.createQmlObject('import "../qml"; Shell { allowTerminal: false }', test)
        fresh.openPage("home"); tryCompare(fresh.motionFor("home"), "running", false, 2500)
        fresh.openPage("clock"); const m = fresh.motionFor("clock")
        tryCompare(m, "running", false, 2500)
        compare(fresh.reducedMotion, false); compare(m.fromIcon, false)
        verify(fresh.beginGesture("home")); fresh.gestureDistance = 120; fresh.gestureDx = 65
        const c = m.screenCentre, w = m.cardRect.width * m.shownZoom, h = m.cardRect.height * m.shownZoom
        fresh.commitGesture(1200, 600)
        fuzzyCompare(m.screenCentre.x, c.x, 0.5); fuzzyCompare(m.screenCentre.y, c.y, 0.5)
        fuzzyCompare(m.cardRect.width * m.shownZoom, w, 0.5); fuzzyCompare(m.cardRect.height * m.shownZoom, h, 0.5)
        fresh.reducedMotion = true; fresh.destroy()
    }
    function test_reviewPartialWidgetRemovalClose() {
        unlock(); shell.reducedMotion = false
        shell.launchFrom("clock", findChild(shell, "homeWidget_clock")); wait(45)
        const m = shell.motionFor("clock")
        verify(m.morph > 0 && m.morph < 0.98)
        shell.removeHomeItem("w:clock"); shell.removeHomeItem("clock"); wait(1)
        const c = m.screenCentre, r = m.cardRect
        shell.goHome()
        verify(shell.onHome("clock"), "Partial launch restores reachable fallback")
        compare(m.launchItem, null)
        fuzzyCompare(m.screenCentre.x, c.x, 0.5); fuzzyCompare(m.screenCentre.y, c.y, 0.5)
        fuzzyCompare(m.cardRect.width, r.width, 0.5); fuzzyCompare(m.cardRect.height, r.height, 0.5)
        fuzzyCompare(m.launchSize.width, shell.appIconSize, 0.5)
        settled("clock"); settled("home")
    }
    function test_reviewInFlightGeometryDerivative() {
        unlock(); shell.reducedMotion = false
        shell.launchFrom("clock", findChild(shell, "homeWidget_clock")); wait(45)
        const m = shell.motionFor("clock")
        const channels = m.children.filter(s => s.precision === 0.05)
        compare(channels.length, 4)
        shell.beginGesture("home"); shell.gestureDistance = 90; shell.gestureDx = 40
        const v = channels.map(s => s.velocity)
        verify(Math.abs(v[0]) + Math.abs(v[1]) + Math.abs(v[2]) + Math.abs(v[3]) > 100)
        const z = m.shownZoom, r = m.cardRect, o = m.zoomOrigin
        const rate = -shell.homeShrink / shell.homeShrinkSpan * Math.exp(-90 / shell.homeShrinkSpan) * 1000
        const expected = [v[0] * z + (r.x + r.width / 2 - o.x) * rate + 500,
                          v[1] * z + (r.y + r.height / 2 - o.y) * rate - shell.height / 2 * rate - 1000,
                          v[2] * z + r.width * rate, v[3] * z + r.height * rate]
        shell.commitGesture(1000, 500)
        for (let i = 0; i < 4; ++i) fuzzyCompare(channels[i].velocity, expected[i], 0.5, "full derivative channel " + i)
        settled("clock"); settled("home")
    }
    function test_reviewRenderedRadiusReversal() {
        unlock(); shell.reducedMotion = false; shell.launchFrom("clock", null); settled("clock")
        shell.beginGesture("home"); shell.gestureDistance = 160; shell.gestureDx = 70
        shell.commitGesture(0, 0)
        const m = shell.motionFor("clock")
        for (let i = 0; i < 100 && m.morph >= 0.7; ++i) wait(4)
        verify(m.morph < 0.7 && m.morph > 0.3)
        const radius = m.cardRadius * m.shownZoom
        verify(radius > 1)
        shell.openPage("clock")
        fuzzyCompare(m.cardRadius * m.shownZoom, radius, 0.01, "Rendered corner radius survives reversal")
        settled("clock"); fuzzyCompare(m.cardRadius, 0, 0.01)
    }
    function test_fixedPixelOpeningRadius_data() {
        return [{tag: "icon", widget: false}, {tag: "widget", widget: true}]
    }
    function test_fixedPixelOpeningRadius(data) {
        unlock(); shell.reducedMotion = false
        shell.launchFrom("clock", data.widget ? findChild(shell, "homeWidget_clock") : null)
        const m = shell.motionFor("clock"), radius = m.session.radius
        verify(radius > 0)
        fuzzyCompare(m.cardRadius * m.shownZoom, radius, 0.01, "Initial captured pixel radius")
        for (const threshold of [0.4, 0.95]) {
            const deadline = Date.now() + 2000
            while (m.morph < threshold && Date.now() < deadline) wait(4)
            verify(m.morph >= threshold && m.running, "Observe expansion before fullscreen handoff")
            if (threshold < 0.85) fuzzyCompare(m.cardRadius * m.shownZoom, radius, 0.01, "Source radius through early expansion")
            else verify(m.cardRadius > 0 && m.cardRadius < radius, "Corners gradually flatten before fullscreen")
        }
        settled("clock")
        compare(m.cardRect.width, shell.width); compare(m.cardRect.height, shell.height)
        compare(m.cardRadius, 0, "Flatten only at fullscreen handoff")
    }
    function comparePose(m, r, message) {
        const c = m.screenCentre
        fuzzyCompare(c.x - m.cardRect.width * m.shownZoom / 2, r.x, 0.5, message + " x")
        fuzzyCompare(c.y - m.cardRect.height * m.shownZoom / 2, r.y, 0.5, message + " y")
        fuzzyCompare(m.cardRect.width * m.shownZoom, r.width, 0.5, message + " width")
        fuzzyCompare(m.cardRect.height * m.shownZoom, r.height, 0.5, message + " height")
    }
    function test_continuityPressedBounds_data() {
        return [{tag: "icon", source: "notesApp", app: "notes"},
                {tag: "home-widget", source: "homeWidget_clock", app: "clock"},
                {tag: "today-widget", source: "todayWidget_notes", app: "notes"}]
    }
    function test_continuityPressedBounds(data) {
        unlock(); settled("home")
        if (data.tag === "today-widget") {
            shell.reducedMotion = false
            drag(60, 300, 200, 0, 8, true)
            tryVerify(() => findChild(shell, "todayView").x > -2, 3000)
        }
        shell.reducedMotion = false
        const source = findChild(shell, data.source)
        mousePress(source, source.width / 2, source.height / 2); wait(80)
        const face = data.tag === "icon" ? source.contentItem.children[0]
                   : data.tag === "home-widget" ? findChild(source, "homeWidgetFace_clock") : source
        const before = renderedRect(face)
        mouseRelease(source, source.width / 2, source.height / 2)
        compare(shell.page, data.app)
        comparePose(findChild(shell, data.app + "Motion"), before, "pressed source")
        settled(data.app)
    }
    function test_continuityDiagonalReversal() {
        unlock(); shell.openPage("clock"); shell.reducedMotion = false
        shell.beginGesture("home"); shell.gestureDistance = 120; shell.gestureDx = 90
        shell.commitGesture(1600, 900); wait(60)
        const m = findChild(shell, "clockMotion"), c = m.screenCentre
        const before = Qt.rect(c.x - m.cardRect.width / 2, c.y - m.cardRect.height / 2, m.cardRect.width, m.cardRect.height)
        shell.openPage("clock")
        comparePose(m, before, "diagonal reversal")
        settled("clock")
    }
    function test_continuityRouteSwitchKeepsVisibleCard() {
        unlock(); shell.launchFrom("clock", findChild(shell, "homeWidget_clock"))
        shell.reducedMotion = false; shell.goHome(); wait(65)
        const m = findChild(shell, "clockMotion"), r = m.cardRect
        const before = Qt.rect(r.x, r.y, r.width, r.height)
        shell.launchFrom("clock", null)
        comparePose(m, before, "route switch")
        settled("clock")
    }
    function test_continuityReducedMotionReleasesWidgetAndGesture() {
        unlock(); shell.launchFrom("clock", findChild(shell, "homeWidget_clock"))
        shell.reducedMotion = false; shell.beginGesture("home")
        shell.gestureDistance = 90; shell.gestureDx = 45
        shell.reducedMotion = true
        compare(shell.gesture, "")
        const face = findChild(shell, "clockWidgetFace")
        compare(face.hideSource, false)
        compare(findChild(shell, "clockMotion").shownZoom, 1)
    }
    function test_continuityRemovedSourceFallback() {
        unlock(); shell.launchFrom("clock", findChild(shell, "homeWidget_clock"))
        shell.reducedMotion = false
        shell.removeHomeItem("w:clock"); wait(10)
        shell.removeHomeItem("clock")
        shell.goHome()
        const m = findChild(shell, "clockMotion")
        compare(m.launchItem, null)
        verify(shell.onHome("clock"), "Missing source gets a reachable icon")
        settled("clock"); settled("home")
        compare(findChild(shell, "clockApp").cover, 0)
    }
    function test_continuityTodaySourceBecomesUnreachable() {
        unlock(); shell.reducedMotion = false
        drag(60, 300, 200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x > -2, 3000)
        shell.launchFrom("notes", findChild(shell, "todayWidget_notes")); settled("notes")
        // A new icon route discards the Today return after the old card lands.
        shell.goHome(); settled("notes"); settled("home")
        drag(300, 300, -200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x < -shell.width + 20, 3000)
        shell.openPage("notes"); settled("notes"); shell.goHome()
        compare(findChild(shell, "notesMotion").launchItem, null)
        settled("notes"); settled("home")
        compare(findChild(shell, "notesWidgetFace").hideSource, false)
    }
    function test_continuityReducedMotionDuringReturn() {
        unlock(); shell.launchFrom("clock", findChild(shell, "homeWidget_clock"))
        shell.reducedMotion = false; shell.goHome(); wait(60)
        shell.reducedMotion = true
        const m = findChild(shell, "clockMotion")
        compare(m.running, false); compare(m.morph, 0)
        compare(findChild(shell, "clockWidgetFace").hideSource, false)
        compare(shell.launchTile, null); compare(shell.lastFlickSpeed, 0)
        fuzzyCompare(shell.homeDepth, 0, 0.001)
    }
    function test_continuityIconSourcesAndBareDock() {
        unlock()
        const face = findChild(shell, "notesIconFace"), image = face.children[0]
        face.app = ""; compare(image.source.toString(), "")
        face.app = "../unknown"; compare(image.source.toString(), "")
        for (const app of shell.appPages) {
            face.app = app; tryCompare(image, "status", Image.Ready)
        }
        face.app = "notes"
        const dock = findChild(shell, "homeDock")
        verify(dock !== null)
        compare(dock.color, undefined, "Dock is a non-painted Item")
        verify(findChild(shell, "settingsApp").visible)
        verify(findChild(shell, "homePill").visible)
    }
    function test_iconRendererKeepsStableTextureAcrossSizes() {
        unlock()
        const face = findChild(shell, "notesIconFace")
        const tile = findChild(shell, "notesApp").contentItem.children[0]
        compare(face.artwork.source, tile.artwork.source)
        compare(face.artwork.sourceSize, tile.artwork.sourceSize,
                "Home and transition share the artwork cache key")
        verify(face.rasterSize >= 512, "Transition artwork is not a small fixed texture")
        const resolution = face.artwork.sourceSize
        shell.reducedMotion = false
        shell.openPage("notes")
        wait(80)
        compare(face.artwork.sourceSize, resolution, "Scaling does not reload the SVG")
        tryCompare(face.artwork, "status", Image.Ready)
        settled("notes")
        shell.goHome(); settled("notes"); settled("home")
    }
    function test_animatedPages() {
        shell.reducedMotion = false
        shell.openPage("home")
        const lock = findChild(shell, "lockPage")
        const motion = findChild(shell, "homeMotion")
        verify(lock.visible, "Outgoing lock is retained")
        verify(!lock.enabled, "Outgoing lock cannot accept input")
        compare(shell.opacity, 1, "Root and status are never faded")
        wait(60)
        verify(motion.progress > 0 && motion.progress < 1, "Native timer sees an intermediate entrance")
        verify(motion.zoom > 1 && motion.zoom < shell.unlockZoom, "Home settles in from an unlock zoom: " + motion.zoom)
        settled("home"); settled("lock")
        verify(!lock.visible)
        for (const name of ["settings", "about", "notes", "clock", "terminal", "calendar", "weather", "home", "quick"]) {
            shell.openPage(name)
            wait(50)
            const incoming = findChild(shell, name + "Motion")
            verify(incoming.progress > 0 && incoming.progress < 1, name + " animates")
            settled(name)
        }
        shell.goBack()
        verify(findChild(shell, "quickPage").visible, "Quick panel retained during dismissal")
        wait(50)
        verify(findChild(shell, "quickMotion").offset < 0, "Quick panel dismisses upward")
        settled("quick"); settled("home")
        verify(!findChild(shell, "quickPage").visible)
    }
    function test_motionInterruptAndFocus() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        shell.openPage("notes"); settled("notes")
        const editor = findChild(shell, "noteEditor")
        editor.forceActiveFocus(); verify(editor.activeFocus)
        for (const name of ["settings", "quick", "about", "clock", "home", "quick", "notes", "home"]) {
            shell.openPage(name)
            wait(25)
        }
        verify(!editor.activeFocus, "Outgoing editor relinquishes focus")
        for (const name of ["lock", "home", "quick", "settings", "about", "notes", "clock", "terminal", "calendar", "weather"]) {
            settled(name)
            compare(findChild(shell, name + "Page").visible, name === "home", name + " has no stuck page")
        }
        click("quickButton"); settled("quick")
        keyClick(Qt.Key_Escape); compare(shell.page, "home"); settled("home")
    }
    function test_motionReducedSettlesImmediately() {
        shell.reducedMotion = false
        shell.openPage("home")
        wait(50)
        shell.openPage("settings")
        wait(40)
        shell.reducedMotion = true
        for (const name of ["lock", "home", "settings"]) {
            const motion = findChild(shell, name + "Motion")
            compare(motion.running, false)
            compare(motion.progress, name === "settings" ? 1 : 0)
            compare(motion.offset, 0)
        }
        shell.openPage("clock")
        compare(findChild(shell, "clockMotion").progress, 1)
        compare(findChild(shell, "settingsPage").visible, false)
    }
    function test_animatedPressAndToggle() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        const app = findChild(shell, "settingsApp")
        mousePress(app, app.width / 2, app.height / 2)
        wait(40)
        verify(app.scale < 1 && app.scale > 0.9, "Press has a native intermediate scale")
        tryCompare(app, "scale", 0.9, 1000)
        mouseRelease(app, app.width / 2, app.height / 2)
        tryCompare(app, "scale", 1)
        settled("settings")
        shell.openPage("quick"); settled("quick")
        const tile = findChild(shell, "bluetoothTile")
        const initial = tile.background.tint.toString()
        tile.toggle(); tile.clicked()
        compare(shell.bluetoothDemo, true)
        wait(40)
        verify(tile.background.tint.toString() !== initial && tile.background.tint.toString() !== shell.blue.toString(), "Glass tint interpolates: " + tile.background.tint)
        shell.reducedMotion = true
        compare(tile.scale, 1)
        compare(tile.background.tint, shell.blue, "Reduced motion completes in-flight feedback")
    }
    function test_animatedAppearance() {
        shell.reducedMotion = false
        const panel = findChild(shell, "lockAppearancePanel")
        panel.open()
        wait(60)
        verify(panel.visible && !panel.motionOpened, "Popup has a shared-engine entrance")
        verify(panel.opacity > 0 && panel.opacity < 1)
        shell.reducedMotion = true
        tryCompare(panel, "motionOpened", true)
        compare(panel.opacity, 1)
        shell.reducedMotion = false
        panel.close()
        wait(50)
        verify(panel.visible && panel.opacity > 0 && panel.opacity < 1, "Popup retained during exit")
        shell.reducedMotion = true
        tryCompare(panel, "visible", false)
        verify(findChild(shell, "customizeLockButton").activeFocus)
        shell.reducedMotion = false
        panel.open(); wait(40); panel.close(); wait(30); panel.open()
        tryCompare(panel, "motionOpened", true)
        compare(panel.opacity, 1)
        panel.close(); tryCompare(panel, "visible", false)
    }
    function test_animatedShortcutsAndCancellation() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        shell.openPage("settings"); settled("settings")
        keyClick(Qt.Key_K, Qt.ControlModifier)
        compare(shell.page, "quick")
        keyClick(Qt.Key_K, Qt.ControlModifier)
        compare(shell.previousPage, "settings", "Repeated quick shortcut preserves return destination")
        keyClick(Qt.Key_Escape)
        compare(shell.page, "settings"); settled("settings"); settled("quick")
        keyClick(Qt.Key_Home, Qt.AltModifier)
        compare(shell.page, "home"); settled("home")
        const app = findChild(shell, "settingsApp")
        mousePress(app, app.width / 2, app.height / 2); wait(40)
        verify(app.scale < 1)
        shell.reducedMotion = true
        compare(app.scale, 1, "In-flight press settles immediately")
        mouseRelease(app, app.width / 2, app.height / 2)
        keyClick(Qt.Key_L, Qt.ControlModifier)
        compare(shell.page, "lock")
        shell.reducedMotion = false
        const panel = findChild(shell, "lockAppearancePanel")
        panel.open(); wait(40)
        keyClick(Qt.Key_K, Qt.ControlModifier)
        compare(shell.page, "lock", "Appearance popup blocks quick shortcut during entrance")
        tryCompare(panel, "opened", true)
        keyClick(Qt.Key_Escape)
        tryCompare(panel, "visible", false)
        verify(findChild(shell, "customizeLockButton").activeFocus)
    }
    function test_unlockDragSnapsBackOrCommits() {
        shell.reducedMotion = false
        // Events target the stationary shell, not the moving lock sheet.
        const surface = shell
        // A short drag is not enough: the sheet follows, then springs back.
        mousePress(surface, 180, 560)
        for (let i = 1; i <= 4; ++i) { mouseMove(surface, 180, 560 - i * 7); wait(16) }
        verify(shell.lockDrag < -10, "Lock follows the pointer: " + shell.lockDrag)
        verify(findChild(shell, "homePage").visible, "Home peeks beneath while dragging")
        mouseRelease(surface, 180, 532)
        compare(shell.page, "lock")
        tryCompare(shell, "lockDrag", 0, 1500)
        // A longer drag commits and hands off without a jump.
        mousePress(surface, 180, 600)
        for (let i = 1; i <= 8; ++i) { mouseMove(surface, 180, 600 - i * 20); wait(16) }
        const peek = shell.unlockPeek
        verify(peek > 0)
        mouseRelease(surface, 180, 440)
        compare(shell.page, "home")
        verify(findChild(shell, "homeMotion").progress >= peek - 0.01, "Unlock continues from the drag position")
        settled("home"); settled("lock")
    }
    function test_controlCenterCoversPage() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        shell.openPage("quick")
        const home = findChild(shell, "homeMotion")
        wait(60)
        verify(findChild(shell, "homePage").visible, "Home recedes behind the control center")
        verify(home.zoom < 1 && home.progress < 1)
        tryCompare(home, "running", false, 1000)
        compare(home.progress, 0, "Covered page fades out so it never bleeds through")
        compare(home.zoom, shell.coveredZoom, "Covered page recedes")
        shell.goBack(); settled("home"); settled("quick")
        compare(home.zoom, 1)
        shell.reducedMotion = true
        shell.openPage("quick")
        compare(home.zoom, shell.coveredZoom)
        compare(findChild(shell, "quickMotion").progress, 1)
    }
    function test_iconReturnIsOneOpaqueSurface() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        const tile = findChild(shell, "clockApp")
        click("clockApp")
        const motion = findChild(shell, "clockMotion")
        wait(60)
        verify(tile.cover > 0.99, "The launched icon hides while its card is out: " + tile.cover)
        verify(motion.morph > 0 && motion.morph < 1, "Launch is in flight")
        verify(motion.morphPos - motion.morph > 0.025,
               "Travel leads growth during launch: " + motion.morph + " / " + motion.morphPos)
        settled("clock")
        shell.goHome()
        const face = tile.contentItem.children[0]
        const card = findChild(shell, "clockPage")
        let handed = false
        function observeHandoff() {
            if (tile.cover === 0) {
                handed = true
                const c = motion.screenCentre
                verify(motion.landed, "Source reveals only after the card landing gate")
                verify(Math.hypot(c.x - motion.launchPoint.x, c.y - motion.launchPoint.y) < 0.5,
                       "Source takes over at its exact return target")
                verify(Math.abs(card.width * motion.shownZoom - tile.iconSize) < 0.5, "Handoff size matches icon")
            }
        }
        tile.coverChanged.connect(observeHandoff)
        const deadline = Date.now() + 4000
        let sawBlend = false
        while (Date.now() < deadline && !(handed && !motion.running)) {
            if (!motion.landed) {
                compare(tile.cover, 1, "Source stays hidden throughout return")
                compare(card.opacity, 1, "Moving surface never fades away")
                compare(findChild(shell, "clockSurface").color.a, 1, "Moving surface stays opaque inside its mask")
                if (card.fill > 0.05 && card.fill < 0.95) sawBlend = true
            }
            compare(face.scale, 1, "No separate landing bounce")
            wait(4)
        }
        tile.coverChanged.disconnect(observeHandoff)
        verify(sawBlend, "App content blends into artwork inside the moving surface")
        verify(handed, "The source takes ownership during bounded observation")
        compare(motion.cardOpacity, 0, "Card gives ownership to the source")
        verify(!motion.running, "Return settles within the bound")
        const mask = findChild(shell, "clockCardMask")
        compare(mask.height, tile.iconSize, "Final clipping height equals icon height")
        compare(mask.width, tile.iconSize, "Final clipping width equals icon width")
        settled("home")
        tryCompare(tile, "cover", 0, 2000)
        tryCompare(tile.contentItem.children[0], "scale", 1, 2000)
    }
    function test_gestureFlickSeedsIndependentPositionMomentum() {
        unlock(); settled("home")
        shell.openPage("clock"); settled("clock")
        shell.reducedMotion = false
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 120
        shell.gestureDx = 30
        shell.commitGesture(1800, 700)
        const motion = findChild(shell, "clockMotion")
        verify(motion.closeBaked)
        verify(motion.morphVelocity < 0, "Finger shrink velocity seeds size spring")
        verify(Math.abs(motion.morphPositionVelocity) > 0.1, "Finger travel seeds position spring")
        verify(Math.abs(motion.morphVelocity - motion.morphPositionVelocity) > 0.05,
               "Size and center carry their actual velocities, not a shared canned kick")
        settled("clock"); settled("home")
    }
    function test_appCornersFlattenOnlyAtTheEnd() {
        const start = shell.iconCornerRadius
        fuzzyCompare(shell.openingCornerRadius(0, start), start, 0.001)
        fuzzyCompare(shell.openingCornerRadius(0.85, start), start, 0.001)
        verify(shell.openingCornerRadius(0.9, start) < start)
        verify(shell.openingCornerRadius(0.95, start) < shell.openingCornerRadius(0.9, start))
        fuzzyCompare(shell.openingCornerRadius(1, start), 0, 0.001)
        fuzzyCompare(shell.openingCornerRadius(1.1, start), 0, 0.001)
    }
    function test_appLaunchesFromIcon() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        click("notesApp")
        const motion = findChild(shell, "notesMotion")
        verify(motion.fromIcon, "App page grows from the tapped icon")
        const card = findChild(shell, "notesPage")
        const face = findChild(shell, "notesIconFace")
        compare(face.parent, findChild(shell, "notesBody"), "Icon artwork shares the card's continuous-corner mask")
        const tile = shell.iconPoint("notes")
        wait(40)
        verify(motion.morph > 0 && motion.morph < 1, "Intermediate morph: " + motion.morph)
        fuzzyCompare(card.faceOpacity + card.fill, 1, 0.001,
                     "Icon fade and app reveal use a single complementary handoff")
        verify(card.radius > 0, "Launching app retains rounded corners while growing")
        verify(card.width < shell.width && card.width >= shell.appIconSize, "Card is between icon and full size: " + card.width)
        const widthProgress = (card.width - motion.launchSize.width) / (shell.width - motion.launchSize.width)
        const heightProgress = (card.height - motion.launchSize.height) / (shell.height - motion.launchSize.height)
        verify(Math.abs(widthProgress - heightProgress) < 0.04,
               "Square icon grows into tall app continuously, not an early tall-card stretch")
        verify(card.y >= -0.5 && card.y + card.height <= shell.height + 0.5,
               "Both ends stay inside the display during the tall-card reveal")
        const body = findChild(shell, "notesBody")
        const appContent = findChild(shell, "notesContent")
        fuzzyCompare(appContent.y, (card.height - shell.height * appContent.scale) / 2, 0.001,
                     "Top and bottom crop remain mirrored")
        verify(Math.abs(card.x + card.width / 2 - tile.x) < 60, "Card grows out of the icon position")
        // Home zooms purely forward/backward around the screen centre (not
        // pulling icons sideways toward the tapped app), while wallpaper dims.
        fuzzyCompare(shell.homeOrigin.x, shell.width / 2, 0.5)
        fuzzyCompare(shell.homeOrigin.y, shell.height / 2, 0.5)
        verify(findChild(shell, "wallpaperDim").opacity > 0)
        verify(shell.appWallpaperBlur > 0, "Wallpaper blurs during app opening")
        const wallpaperBlur = findChild(shell, "wallpaperTransitionBlur")
        verify(wallpaperBlur.blur >= shell.appWallpaperBlur)
        compare(findChild(shell, "homeWallpaper").layer.enabled, true)
        settled("notes")
        compare(card.width, shell.width); compare(card.height, shell.height)
        compare(card.radius, 0, "A fully opened app fills the screen without rounded app corners")
        compare(face.visible, false)
        shell.goHome()
        wait(60)
        verify(motion.morph < 1 && card.width < shell.width, "Closing app shrinks back into its icon")
        verify(card.opacity === 1 && card.visible, "Card stays opaque while it flies home")
        verify(shell.appWallpaperBlur > 0, "Wallpaper remains blurred during closing")
        settled("notes"); settled("home")
        compare(motion.morph, 0)
        compare(card.visible, false)
        fuzzyCompare(shell.appWallpaperBlur, 0, 0.001, "Wallpaper sharpens when back home")
    }
    function test_simultaneousArrivalAndParallax() {
        shell.reducedMotion = false
        shell.openPage("home")
        wait(40)
        const apps = ["clockApp", "aboutApp", "settingsApp", "terminalApp"].map(n => findChild(shell, n))
        for (const app of apps)
            verify(app.opacity > 0 && app.opacity < 1, app.objectName + " arrives at the same time: " + app.opacity)
        // Simultaneous: every icon is at the same point of its arrival.
        for (const app of apps) fuzzyCompare(app.opacity, apps[0].opacity, 0.001)
        // Radial: edge icons travel outward-in, in opposite directions.
        verify(apps[0].transform[0].x < 0 && apps[3].transform[0].x > 0, "Icons converge from the edges")
        for (const app of apps) {
            verify(Math.abs(app.transform[0].x) < 40 && Math.abs(app.transform[0].y) < 50,
                   "Icon fly-in stays near its home position")
            verify(app.scale < 1.12, "Fly-in does not inflate icons excessively")
        }
        const wall = findChild(shell, "wallpaperImage")
        verify(shell.homeDepth > 0)
        compare(wall.scale, 1, "Wallpaper stays still while the icons zoom")
        mouseMove(shell, 20, 20); wait(100)
        compare(wall.transform.length, 0, "No pointer parallax on the wallpaper")
        settled("home")
        for (const app of apps) { tryCompare(app, "opacity", 1, 1000); tryCompare(app.transform[0], "x", 0, 1500) }
        compare(wall.scale, 1)
        // Opening an app recedes the home screen (zoom < 1) and zooms the
        // wallpaper noticeably in; closing zooms both back to 1.0.
        shell.openPage("clock"); wait(80)
        verify(findChild(shell, "homeMotion").zoom < 1, "Home recedes behind a launching app: " + findChild(shell, "homeMotion").zoom)
        verify(wall.scale > 1.02, "Wallpaper zooms noticeably in while opening an app: " + wall.scale)
        settled("clock")
        verify(wall.scale >= 1.23, "Wallpaper reaches stronger zoom depth when app is open: " + wall.scale)
        shell.goHome(); wait(80)
        verify(wall.scale > 1.02 && wall.scale < 1.24, "Wallpaper zooms back out while closing an app: " + wall.scale)
        settled("clock"); settled("home")
        fuzzyCompare(wall.scale, 1, 0.001, "Wallpaper returns to scale 1 on Home")
        // Launching from a widget triggers the exact same wallpaper zoom & Home recede.
        const hw = findChild(shell, "homeWidget_weather")
        mouseClick(hw, hw.width / 2, hw.height / 2); wait(80)
        verify(findChild(shell, "homeMotion").zoom < 1, "Home recedes behind a launching widget")
        verify(wall.scale > 1.02, "Wallpaper zooms in while opening from a widget: " + wall.scale)
        settled("weather")
        verify(wall.scale > 1.10, "Wallpaper reaches full zoom depth when widget app is open: " + wall.scale)
        shell.goHome(); settled("weather"); settled("home")
        fuzzyCompare(wall.scale, 1, 0.001, "Wallpaper returns to scale 1 after widget close")
        shell.reducedMotion = true
        shell.openPage("clock"); shell.goHome()
        compare(findChild(shell, "homeMotion").zoom, 1)
        compare(wall.scale, 1)
        compare(apps[0].opacity, 1)
    }
    function test_translucentPanelsHaveSharedBlurMaterial() {
        unlock()
        for (const name of ["launcherBar", "searchKeyboard", "quickMenu", "gallerySurface", "banner"]) {
            const surface = findChild(shell, name)
            verify(surface !== null, name + " exists")
            const blur = findChild(surface, "glassBackdrop")
            verify(blur !== null, name + " uses shared backdrop blur")
            verify(blur.backdrop !== surface, "Blur cannot recursively capture itself")
        }
    }
    function test_unlockDragDrivesArrival() {
        shell.reducedMotion = false
        const app = findChild(shell, "settingsApp")
        mousePress(shell, 180, 600)
        for (let i = 1; i <= 6; ++i) { mouseMove(shell, 180, 600 - i * 20); wait(16) }
        verify(app.transform[0].x < 0, "Icons sit displaced while the lock is dragged")
        mouseRelease(shell, 180, 480)
        compare(shell.page, "home")
        verify(app.transform[0].x < 0, "Fly-in continues after release, no jump to rest")
        settled("home")
        tryCompare(app, "opacity", 1, 1000)
        tryCompare(app.transform[0], "x", 0, 1000)
    }
    function test_lockAndNavigation() {
        shell.goHome(); compare(shell.page, "lock")
        shell.openPage("settings"); compare(shell.page, "lock")
        unlock()
        click("settingsApp"); compare(shell.page, "settings")
        click("settingsAboutButton"); compare(shell.page, "about")
        keyClick(Qt.Key_Escape); compare(shell.page, "home")
        click("clockApp"); compare(shell.page, "clock")
        click("homeButton"); compare(shell.page, "home")
        click("settingsApp"); click("lockButton"); compare(shell.page, "lock")
    }
    function test_quickSettingsState() {
        unlock(); click("quickButton"); compare(shell.page, "quick")
        click("wifiTile"); compare(shell.wifiDemo, true)
        click("wifiTile"); compare(shell.wifiDemo, false)
        click("bluetoothTile"); compare(shell.bluetoothDemo, true)
        click("quietTile"); compare(shell.quietDemo, true)
        click("soundTile"); compare(shell.soundDemo, false)
        keyClick(Qt.Key_Escape); compare(shell.page, "home")
        click("settingsApp"); click("quickButton"); keyClick(Qt.Key_Escape)
        compare(shell.page, "settings")
    }
    function test_customization() {
        unlock(); click("settingsApp")
        click("motionButton"); compare(shell.reducedMotion, false)
        click("motionButton"); compare(shell.reducedMotion, true)
        click("textSizeButton"); compare(shell.largeText, true)
        click("whiteButton"); compare(shell.accent.toString(), "#f4f6f7")
        click("cyanButton"); compare(shell.accent.toString(), "#86dfed")
    }
    function test_keyboardAndNotes() {
        const button = findChild(shell, "unlockButton")
        button.forceActiveFocus()
        verify(button.activeFocus)
        keyClick(Qt.Key_Return); compare(shell.page, "home")
        const settings = findChild(shell, "settingsApp")
        settings.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        verify(!settings.activeFocus, "Tab moves focus to the next control")
        click("notesApp")
        const editor = findChild(shell, "noteEditor")
        editor.forceActiveFocus(); editor.text = "Native test note"
        compare(shell.note, "Native test note")
        click("homeButton"); click("notesApp"); compare(editor.text, "Native test note")
        keyClick(Qt.Key_Escape); compare(shell.page, "home")
    }
    function test_largerTextNavigation() {
        shell.largeText = true
        unlock(); click("settingsApp"); compare(shell.page, "settings")
        click("homeButton"); click("quickButton"); compare(shell.page, "quick")
        click("wifiTile"); compare(shell.wifiDemo, true)
        click("homeButton"); click("aboutApp"); compare(shell.page, "about")
    }
    function test_liveClock() {
        shell.now = new Date(2026, 11, 16, 9, 42, 0)
        compare(shell.timeText, "09:42")
        compare(findChild(shell, "lockHours").text, "09")
        compare(findChild(shell, "lockMinutes").text, "42")
        compare(findChild(shell, "lockDate").text, Qt.formatDate(shell.now, "MMM dd  ddd"))
        shell.now = new Date(2026, 11, 16, 0, 5, 0)
        compare(findChild(shell, "lockHours").text, "00")
        compare(findChild(shell, "lockMinutes").text, "05")
        shell.now = new Date()
        compare(shell.timeText, Qt.formatTime(new Date(), "HH:mm"))
    }
    function test_lockTypography() {
        const loader = findChild(shell, "lockFontLoader")
        tryCompare(loader, "status", FontLoader.Ready)
        verify(loader.name.indexOf("Barlow Condensed") !== -1, "Bundled condensed font is loaded")
        const hours = findChild(shell, "lockHours")
        const minutes = findChild(shell, "lockMinutes")
        compare(hours.font.weight, Font.ExtraLight)
        compare(minutes.font.weight, Font.ExtraLight)
        compare(hours.color, minutes.color, "Both clock rows share one color")
        compare(hours.renderType, Text.QtRendering)
        for (const t of hours.transform)
            verify(t.xScale === undefined && t.yScale === undefined, "Clock outlines are only translated, never geometrically stretched")
        verify(hours.width <= shell.width * 0.45)
        verify(minutes.width <= shell.width * 0.45)
        for (let value = 0; value < 60; ++value) {
            shell.now = new Date(2026, 11, 16, value % 24, value, 0)
            waitForPolish(hours)
            verify(hours.paintedWidth <= hours.width, "All hour pairs fit the narrow clock: " + hours.text + " width " + hours.paintedWidth)
            verify(minutes.paintedWidth <= minutes.width, "All minute pairs fit the narrow clock: " + minutes.text + " width " + minutes.paintedWidth)
        }
        shell.now = new Date()
    }
    function test_lockSwipeEntry() {
        const lock = findChild(shell, "lockPage")
        mouseDrag(lock, 180, 580, 0, -100, Qt.LeftButton)
        tryCompare(shell, "page", "home")
    }
    function test_lockAppearance() {
        click("customizeLockButton")
        const panel = findChild(shell, "lockAppearancePanel")
        tryCompare(panel, "opened", true)
        waitForPolish(panel.contentItem)
        compare(shell.page, "lock")
        compare(shell.locked, true)
        click("lockWhiteButton")
        compare(shell.lockMinuteColor.toString(), "#ffffff")
        compare(findChild(shell, "lockHours").color, findChild(shell, "lockMinutes").color)
        click("lockTwilightButton")
        compare(shell.lockWallpaper, "twilight")
        click("lockAppearanceDoneButton")
        tryCompare(panel, "opened", false)
        compare(shell.page, "lock")
        click("customizeLockButton")
        tryCompare(panel, "opened", true)
        click("lockBlueButton")
        compare(shell.lockMinuteColor.toString(), "#b9e0f3")
        compare(findChild(shell, "lockHours").color, findChild(shell, "lockMinutes").color)
        click("lockMistButton")
        compare(shell.lockWallpaper, "mist")
        click("lockAppearanceDoneButton")
        tryCompare(panel, "opened", false)
        unlock()
    }
    function test_lockAppearanceKeyboard() {
        const customize = findChild(shell, "customizeLockButton")
        customize.forceActiveFocus()
        keyClick(Qt.Key_Return)
        const panel = findChild(shell, "lockAppearancePanel")
        tryCompare(panel, "opened", true)
        keyClick(Qt.Key_Escape)
        tryCompare(panel, "opened", false)
        compare(shell.page, "lock")
        verify(customize.activeFocus)
        const enter = findChild(shell, "unlockButton")
        enter.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(shell.page, "home")
    }
    function test_brightnessKeyboard() {
        unlock(); click("quickButton")
        const slider = findChild(shell, "brightnessSlider")
        verify(slider.width >= 44 && slider.height >= 44)
        slider.forceActiveFocus()
        const initial = shell.brightnessDemo
        keyClick(Qt.Key_Right)
        verify(shell.brightnessDemo > initial)
        keyClick(Qt.Key_Escape); click("quickButton")
        verify(shell.brightnessDemo > initial, "Demo brightness survives navigation")
    }
    // Drags in shell coordinates, one step per frame like a finger.
    function drag(x, y, dx, dy, steps, release) {
        mousePress(shell, x, y)
        for (let i = 1; i <= steps; ++i) { mouseMove(shell, x + dx * i / steps, y + dy * i / steps); wait(16) }
        if (release !== false) mouseRelease(shell, x + dx, y + dy)
    }
    function test_homeIndicatorAndNoButtonRow() {
        unlock(); click("notesApp")
        compare(findChild(shell, "backButton"), null, "Gesture navigation replaces the back button")
        compare(findChild(shell, "navLockButton"), null)
        click("homeButton"); compare(shell.page, "home")
        shell.openPage("quick")
        keyClick(Qt.Key_Escape); compare(shell.page, "home")
    }
    function test_closeCoordinatesSizeAndIconPlacement() {
        unlock(); settled("home")
        shell.openPage("notes"); settled("notes")
        shell.reducedMotion = false
        shell.goHome()
        const motion = findChild(shell, "notesMotion")
        tryVerify(() => motion.morphPos <= 0.55, 2000)
        verify(motion.morph > 0 && motion.morph < 1, "Return is in flight")
        verify(motion.morphPos - motion.morph > 0.12 && motion.morphPos - motion.morph < 0.30,
               "Close shrinks earlier while retaining its travel timing: size " + motion.morph + " position " + motion.morphPos)
        verify(motion.running && motion.morphPos > motion.morph,
               "Position continues after the earlier shrink: " + motion.morphPos)
        const widthProgress = (motion.cardRect.width - motion.launchSize.width) / (shell.width - motion.launchSize.width)
        verify(motion.morphPos - widthProgress > 0.12,
               "Rendered card width must shrink earlier too: " + widthProgress)
        verify(!motion.landed, "Small card still travels before icon handoff")
        settled("notes"); settled("home")
    }
    function test_homeSwipeFromApp() {
        unlock(); shell.reducedMotion = false
        click("clockApp"); settled("clock")
        const clock = findChild(shell, "clockMotion")
        // Mid-gesture: the app shrinks into a card and home shows beneath.
        drag(180, 748, 40, -120, 6, false)
        compare(shell.gesture, "home")
        verify(clock.shownZoom < 0.9, "App card shrinks with the finger: " + clock.shownZoom)
        fuzzyCompare(clock.shownX, 40, 0.5, "Card follows the finger sideways 1:1")
        // The card's bottom edge stays under the finger.
        fuzzyCompare(shell.height / 2 * (1 + clock.shownZoom) + clock.shownY, shell.height - 120, 1)
        verify(findChild(shell, "homePage").visible && shell.homeOpacity > 0, "Home is revealed beneath")
        fuzzyCompare(findChild(shell, "settingsApp").transform[0].x, 0, 0.01, "Home icons do not drift laterally during app close")
        fuzzyCompare(shell.homeOrigin.x, shell.width / 2, 0.5, "Home zooms purely forward/backward around screen centre")
        fuzzyCompare(shell.homeOrigin.y, shell.height / 2, 0.5, "Home zooms purely forward/backward around screen centre")
        const before = clock.screenCentre, widthBefore = clock.cardRect.width * clock.shownZoom
        mouseRelease(shell, 220, 628)
        compare(shell.page, "home")
        compare(shell.gesture, "")
        const after = clock.screenCentre
        verify(Math.hypot(after.x - before.x, after.y - before.y) < 1, "Card is handed off where it is on screen, no jump")
        fuzzyCompare(clock.cardRect.width * clock.shownZoom, widthBefore, 1, "Card keeps its on-screen size at release")
        // Position-dependent closing arc: straight when vertically aligned or
        // horizontally aligned with the icon; curves upward when the icon is
        // above the release position and downward when the icon is below it.
        const goal = shell.iconPoint("clock")
        const beforeX = before.x, beforeY = before.y
        for (let i = 0; i < 12; ++i) {
            wait(16)
            const c = clock.screenCentre
            // Clock sits above the release point (goal.y < beforeY), so the card
            // moves upward toward its icon and never drops below the release Y.
            verify(c.y <= beforeY + 0.5, "Card arcs upward toward top icon: " + c.y)
            // It shrinks first: halfway home in position, it is already well past halfway in size.
            if (clock.morphPos < 0.55 && clock.morphPos > 0.3)
                verify(clock.morph < 1 && clock.morphPos < 1, "Size and position both carry the release into closing")
        }
        verify(clock.fromIcon && clock.morph <= 1, "Card flies into its home icon")
        // By the time the card is nearly icon-sized it sits on its icon: the
        // gesture's leftover lift/shift/shrink is folded away, so there is no
        // second icon beside it and no jump at the hand-off.
        for (let i = 0; i < 200 && !clock.landed; ++i) wait(4)
        verify(clock.landed, "Card reaches its icon")
        const icon = shell.iconPoint("clock"), cc = clock.screenCentre
        verify(Math.hypot(cc.x - icon.x, cc.y - icon.y) < 16 && clock.cardRect.width * clock.shownZoom < shell.appIconSize + 10,
               "Card is nearly on its icon and icon-sized at the hand-off: " + cc.x.toFixed(1) + "," + cc.y.toFixed(1))
        settled("clock"); settled("home")
    }
    function test_closeSeamlessHandoffs_data() {
        return [{ tag: "slow", speed: 300, lateral: 0 },
                { tag: "fast", speed: 3200, lateral: 0 },
                { tag: "diagonal", speed: 2400, lateral: 1800 }]
    }
    function test_closeSeamlessHandoffs(data) {
        unlock(); shell.reducedMotion = false
        click("clockApp"); settled("clock"); settled("home")
        const motion = shell.motionFor("clock")
        const tile = findChild(shell, "clockApp")
        const card = findChild(shell, "clockPage")
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 140
        shell.gestureDx = 35
        const before = motion.screenCentre
        const width = motion.cardRect.width * motion.shownZoom
        const height = motion.cardRect.height * motion.shownZoom
        const radius = motion.cardRadius * motion.shownZoom
        const wallpaper = findChild(shell, "wallpaperImage").scale
        shell.commitGesture(data.speed, data.lateral)
        verify(Math.hypot(motion.screenCentre.x - before.x, motion.screenCentre.y - before.y) < 0.5,
               "Release preserves card position")
        fuzzyCompare(motion.cardRect.width * motion.shownZoom, width, 0.5, "Release preserves width")
        fuzzyCompare(motion.cardRect.height * motion.shownZoom, height, 0.5, "Release preserves height")
        fuzzyCompare(motion.cardRadius * motion.shownZoom, radius, 0.5, "Release preserves corner radius")
        fuzzyCompare(findChild(shell, "wallpaperImage").scale, wallpaper, 0.001, "Wallpaper has no release jump")
        const deadline = Date.now() + 5000
        while (!motion.landed && Date.now() < deadline) {
            compare(tile.cover, 1, "No duplicate source icon before landing")
            compare(card.opacity, 1, "Moving card stays opaque until handoff")
            wait(4)
        }
        verify(motion.landed, "Return reaches landing gate")
        compare(tile.cover, 0, "Source icon appears at landing")
        verify(Math.hypot(motion.screenCentre.x - motion.liveLaunchPoint.x,
                          motion.screenCentre.y - motion.liveLaunchPoint.y) < 0.5, "Landing is position-exact")
        fuzzyCompare(motion.cardRect.width * motion.shownZoom, tile.iconSize, 0.5, "Landing is size-exact")
        compare(tile.contentItem.children[0].scale, 1, "No second landing bounce")
        settled("clock"); settled("home")
    }
    function test_closeDepthScalesWithReleaseVelocity() {
        unlock()
        function widthAfterRelease(speed) {
            shell.reducedMotion = true
            shell.openPage("clock", shell.iconPoint("clock"))
            settled("clock"); settled("home")
            shell.reducedMotion = false
            const motion = shell.motionFor("clock")
            verify(shell.beginGesture("home"))
            shell.gestureDistance = 140
            shell.commitGesture(speed, 0)
            // Compare at equal travel progress rather than wall-clock waits:
            // render frames can arrive late while the OS build runs in parallel.
            let previousPosition = motion.morphPos
            let previousWidth = motion.cardRect.width
            let width = previousWidth
            for (let i = 0; i < 150 && motion.morphPos > 0.6; ++i) {
                previousPosition = motion.morphPos
                previousWidth = motion.cardRect.width
                wait(4)
            }
            verify(motion.morphPos <= 0.6, "Return reaches sample position")
            const span = previousPosition - motion.morphPos
            const fraction = span > 0 ? (previousPosition - 0.6) / span : 1
            width = previousWidth + (motion.cardRect.width - previousWidth) * fraction
            settled("clock"); settled("home")
            return width
        }
        const slow = widthAfterRelease(400)
        const medium = widthAfterRelease(1600)
        const fast = widthAfterRelease(3200)
        verify(medium < slow, "Medium swipe should recede more: " + medium + " vs " + slow)
        const iconWidth = shell.motionFor("clock").launchSize.width
        verify(fast < medium, "Faster swipe should continuously increase recession: " + fast + " vs " + medium)
        verify(fast - iconWidth > (medium - iconWidth) * 0.50,
               "Velocity response stays gentle rather than collapsing the app: " + fast + " vs " + medium)
        verify(fast > 0, "Depth shrink must retain a positive canvas")
    }
    function test_closeRecedesWithoutFlickThrow_data() {
        return [{ tag: "upward", lateral: 0 }, { tag: "diagonal", lateral: 3000 }]
    }
    function test_closeRecedesWithoutFlickThrow(data) {
        unlock(); shell.reducedMotion = false
        click("clockApp"); settled("clock"); settled("home")
        const motion = findChild(shell, "clockMotion")
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 140
        shell.commitGesture(4000, data.lateral)
        const start = motion.screenCentre
        const target = motion.launchPoint
        let previousDistance = Math.hypot(start.x - target.x, start.y - target.y)
        for (let i = 0; i < 100 && motion.running; ++i) {
            wait(16)
            const center = motion.screenCentre
            verify(center.y >= Math.min(start.y, target.y) - 0.5 && center.y <= Math.max(start.y, target.y) + 0.5,
                   "Closing card must not swoop upward beyond its direct return: " + center.y)
            verify(center.x >= Math.min(start.x, target.x) - 0.5 && center.x <= Math.max(start.x, target.x) + 0.5,
                   "Closing card must not be thrown sideways: " + center.x)
            const distance = Math.hypot(center.x - target.x, center.y - target.y)
            verify(distance <= previousDistance + 0.5, "Card recedes and travels directly home")
            previousDistance = distance
        }
        settled("clock"); settled("home")
    }
    // Home: swipe up opens the app drawer, swipe down opens search; both
    // follow the finger, close on Escape, and launch apps.
    function test_homeGridAndSearchPill() {
        unlock(); settled("home")
        const clock = findChild(shell, "clockApp"), about = findChild(shell, "aboutApp"), notes = findChild(shell, "notesApp")
        const calendar = findChild(shell, "calendarApp")
        compare(clock.y, about.y, "Grid icons share a row")
        verify(calendar.x - clock.x > 70 && calendar.x - clock.x < 90, "Four columns: " + (calendar.x - clock.x))
        verify(about.x - clock.x > 3 * 70, "About in the fourth column")
        verify(notes.mapToItem(shell, 0, 0).y > 620, "Notes lives in the dock")
        const pill = findChild(shell, "homeSearchPill")
        mouseClick(pill, pill.width / 2, pill.height / 2)
        compare(shell.launcherMode, "search")
        tryCompare(shell, "launcherReveal", 1, 2000)
        keyClick(Qt.Key_Escape)
        tryCompare(shell, "launcherMode", "", 2000)
    }
    function test_homeDrawerAndSearch() {
        unlock(); shell.reducedMotion = false; settled("home")
        drag(180, 300, 0, -120, 6, false)
        compare(shell.launcherMode, "drawer")
        verify(shell.launcherReveal > 0.15 && shell.launcherReveal < 0.5, "Drawer follows the finger: " + shell.launcherReveal)
        mouseRelease(shell, 180, 180)
        tryCompare(shell, "launcherReveal", 1, 2000)
        keyClick(Qt.Key_Escape)
        tryCompare(shell, "launcherMode", "", 2000)
        drag(180, 200, 0, 200, 8, true)
        tryCompare(shell, "launcherReveal", 1, 2000)
        compare(shell.launcherMode, "search")
        tryVerify(() => findChild(shell, "launcherField").activeFocus, 1000, "Search field takes focus")
        keyClick(Qt.Key_C); keyClick(Qt.Key_L)
        compare(shell.launcherQuery, "cl")
        const hit = findChild(shell, "launcherHit_clock")
        verify(hit !== null, "Clock found")
        mouseClick(hit)
        tryCompare(shell, "page", "clock", 1000)
        tryCompare(shell, "launcherMode", "", 2000)
        settled("clock")
    }
    // Reopening an app while its gesture close is still flying must grow it
    // back to full screen, not to the pose the finger released it in.
    function test_reopenDuringGestureClose() {
        unlock(); shell.reducedMotion = false
        click("settingsApp"); settled("settings")
        drag(180, 750, 0, -320, 8, true)
        wait(60)
        compare(shell.page, "home")
        shell.openPage("settings"); settled("settings")
        const card = findChild(shell, "settingsPage")
        tryCompare(card, "width", shell.width, 2000)
        compare(card.height, shell.height)
        compare(card.x, 0); compare(card.y, 0)
    }
    // A swipe too short to move anything still ends its gesture.
    function test_tinyCancelEndsGesture() {
        unlock(); shell.reducedMotion = false
        shell.openPage("quick"); settled("quick")
        drag(180, 400, 0, 2, 2, true)
        tryCompare(shell, "gesture", "", 1000)
    }
    function test_iconContinuesCardOnLanding() {
        unlock(); shell.reducedMotion = false
        click("clockApp"); settled("clock")
        const clock = findChild(shell, "clockMotion"), tile = findChild(shell, "clockApp")
        const shift = findChild(tile, "landShift")
        drag(180, 748, 30, -260, 10); mouseRelease(shell, 210, 488)
        // The card stays solid (no fade-in of the icon at its slot) until it
        // is nearly there; then the icon takes over its exact position.
        let handed = false
        for (let i = 0; i < 90; ++i) {
            if (!handed && tile.cover === 0) {
                handed = true
                const c = clock.screenCentre, home = tile.mapToItem(shell, tile.iconCenter.x, tile.iconCenter.y)
                // Sampled every 16 ms, so the icon may already be a frame on.
                fuzzyCompare(shift.x, c.x - home.x, 4, "Icon starts where the card is (x)")
                fuzzyCompare(shift.y, c.y - home.y, 4, "Icon starts where the card is (y)")
                verify(Math.hypot(c.x - home.x, c.y - home.y) < 0.5, "Card arrives before ownership changes")
            }
            if (!handed) compare(clock.cardOpacity, 1, "Card stays solid until the hand-off")
            if (handed) { compare(shift.x, 0); compare(shift.y, 0) }
            wait(16)
        }
        verify(handed, "The icon took over")
        tryVerify(() => Math.abs(shift.y) < 0.1 && Math.abs(shift.x) < 0.1, 2000)
        settled("clock"); settled("home")
    }
    function test_homeSwipeSpringsBack() {
        unlock(); shell.reducedMotion = false
        click("notesApp"); settled("notes")
        drag(180, 748, 0, -40, 4, false); wait(150); mouseRelease(shell, 180, 708)
        compare(shell.page, "notes", "A short slow swipe does not go home")
        tryCompare(shell, "gesture", "", 1500)
        compare(findChild(shell, "notesMotion").shownZoom, 1)
    }
    function test_homeSwipeProjectsReleaseMomentum() {
        unlock(); shell.reducedMotion = false
        click("notesApp"); settled("notes")
        const notes = findChild(shell, "notesMotion")
        // A short but fast flick projects past the threshold and goes home.
        drag(180, 748, 0, -70, 3, false); mouseRelease(shell, 180, 678)
        compare(shell.page, "home", "Momentum carries a short flick home")
        // The flick's speed carries it home: it is well on its way quickly.
        const releasedY = notes.screenCentre.y
        wait(80)
        verify(notes.screenCentre.y > releasedY + 20, "Card heads down into its icon at once: " + releasedY + " -> " + notes.screenCentre.y)
        settled("notes"); settled("home")
        // Dragging far then pulling back down cancels: the motion, not the distance, decides.
        click("notesApp"); settled("notes")
        mousePress(shell, 180, 748)
        for (let i = 1; i <= 8; ++i) { mouseMove(shell, 180, 748 - i * 25); wait(16) }
        for (let i = 1; i <= 4; ++i) { mouseMove(shell, 180, 548 + i * 20); wait(16) }
        mouseRelease(shell, 180, 628)
        compare(shell.page, "notes", "Swiping back down returns to the app")
        tryCompare(shell, "gesture", "", 1500)
        compare(notes.shownZoom, 1)
    }
    function test_backSwipe() {
        unlock(); shell.reducedMotion = false
        click("aboutApp"); settled("about")
        const about = findChild(shell, "aboutMotion")
        const indicator = findChild(shell, "backIndicator")
        drag(8, 400, 90, 0, 6, false)
        compare(shell.gesture, "back")
        compare(shell.gestureSide, 1)
        verify(about.shownX > 60, "Page follows the finger: " + about.shownX)
        verify(about.shownZoom < 1 && about.shownZoom >= 0.85, "Page shrinks into a card: " + about.shownZoom)
        verify(about.cardRadius > 0, "Card corners round while dragged")
        verify(indicator.visible && indicator.opacity > 0, "Back indicator shows during the drag")
        verify(indicator.x + indicator.width / 2 < shell.width / 2, "Indicator sits on the left edge: " + indicator.x)
        fuzzyCompare(indicator.y + indicator.height / 2, 400, 1, "Indicator follows the finger's height")
        compare(indicator.armed, false, "Not armed under the threshold")
        wait(150); mouseRelease(shell, 98, 400)
        compare(shell.page, "about", "Under the threshold, back springs back")
        tryCompare(shell, "gesture", "", 1500)
        compare(about.shownZoom, 1)
        compare(about.shownX, 0)
        tryCompare(indicator, "visible", false, 1500)
        // Committed: the card continues from the finger pose into its icon.
        drag(8, 400, 200, 0, 8, false)
        verify(indicator.armed, "Indicator arms past the threshold")
        tryVerify(() => indicator.arm > 0.5, 1000, "Arm spring pops")
        const zoomAtRelease = about.shownZoom, atRelease = about.screenCentre
        const widthAtRelease = about.cardRect.width * zoomAtRelease
        mouseRelease(shell, 208, 400)
        compare(shell.page, "home")
        verify(Math.hypot(about.screenCentre.x - atRelease.x, about.screenCentre.y - atRelease.y) < 1, "Sideways pose is handed off, no jump")
        fuzzyCompare(about.cardRect.width * about.shownZoom, widthAtRelease, 1, "Card continues from its release size")
        verify(about.fromIcon, "Card closes into its icon")
        compare(about.morphTarget, 0)
        const icon = shell.iconPoint("about")
        fuzzyCompare(about.launchPoint.x, icon.x, 0.5)
        fuzzyCompare(about.launchPoint.y, icon.y, 0.5)
        settled("about"); settled("home")
        compare(about.shiftX, 0)
        compare(about.morph, 0)
        tryCompare(indicator, "visible", false, 1500)
    }
    function test_backSwipeFromRightEdge() {
        unlock(); shell.reducedMotion = false
        click("notesApp"); settled("notes")
        const notes = findChild(shell, "notesMotion")
        const indicator = findChild(shell, "backIndicator")
        drag(352, 300, -200, 0, 8, false)
        compare(shell.gesture, "back")
        compare(shell.gestureSide, -1)
        verify(notes.shownX < -150, "Page follows the finger leftward: " + notes.shownX)
        verify(notes.shownZoom < 1)
        verify(indicator.visible && indicator.opacity > 0)
        verify(indicator.x + indicator.width / 2 > shell.width / 2, "Indicator sits on the right edge: " + indicator.x)
        const leftAt = notes.screenCentre
        mouseRelease(shell, 152, 300)
        compare(shell.page, "home")
        verify(Math.hypot(notes.screenCentre.x - leftAt.x, notes.screenCentre.y - leftAt.y) < 1, "Leftward pose is handed off, no jump")
        verify(notes.fromIcon && notes.morphTarget === 0, "Card closes into its icon")
        settled("notes"); settled("home")
        compare(notes.shiftX, 0)
        tryCompare(indicator, "visible", false, 1500)
    }
    function test_backSwipeRightEdgeCancels() {
        unlock(); shell.reducedMotion = false
        click("clockApp"); settled("clock")
        const clock = findChild(shell, "clockMotion")
        drag(352, 400, -60, 0, 4, false); wait(150); mouseRelease(shell, 292, 400)
        compare(shell.page, "clock", "A short slow swipe springs back")
        tryCompare(shell, "gesture", "", 1500)
        compare(clock.shownX, 0)
        compare(clock.shownZoom, 1)
        compare(clock.fromIcon && clock.morph < 1, false, "Cancel does not start the icon close")
        tryCompare(findChild(shell, "backIndicator"), "visible", false, 1500)
    }
    function test_pullDownControlCenterAndDismiss() {
        unlock(); shell.reducedMotion = false
        settled("home")
        const quick = findChild(shell, "quickMotion")
        drag(60, 10, 0, 80, 5, false)
        compare(shell.gesture, "pull")
        verify(quick.visibility > 0 && quick.visibility < 1, "Control center fades in with the finger: " + quick.visibility)
        mouseRelease(shell, 180, 90)
        compare(shell.page, "quick")
        settled("quick")
        // Swipe up anywhere on it to dismiss.
        drag(180, 600, 0, -160, 8)
        compare(shell.page, "home")
        settled("quick"); settled("home")
        // Taps still reach controls under the gesture surfaces.
        shell.reducedMotion = true
        click("quickButton"); click("wifiTile"); compare(shell.wifiDemo, true)
    }
    function test_gesturesDisabledWhileLocked() {
        drag(60, 10, 0, 120, 5)
        compare(shell.page, "lock")
        compare(shell.gesture, "")
    }
    function test_springsCarryVelocityAndRetarget() {
        shell.reducedMotion = false
        unlock(); settled("home")
        // Interrupting a launch mid-flight retargets from the current state.
        click("aboutApp")
        const about = findChild(shell, "aboutMotion")
        wait(80)
        const mid = about.morph
        verify(mid > 0 && mid < 1)
        shell.goHome()
        wait(20)
        verify(about.morph > 0 && about.morph < 1, "Reverses smoothly, no jump: " + about.morph)
        settled("about"); settled("home")
        // Launch is critically damped: no overshoot wobble on tap launch.
        click("clockApp")
        const clock = findChild(shell, "clockMotion")
        let peak = 0
        for (let i = 0; i < 60 && clock.running; ++i) { peak = Math.max(peak, clock.morph); wait(16) }
        verify(peak > 0.99 && peak <= 1.001, "Launch settles cleanly without wobble: " + peak)
        settled("clock")
        compare(clock.morph, 1)
        // Slow close stays critically damped (no backward dip or bounce).
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 140
        shell.commitGesture(200, 0)
        let slowMinWidth = 999, slowMaxHomeZoom = 0
        for (let i = 0; i < 80 && (clock.running || shell.motionFor("home").running); ++i) {
            slowMinWidth = Math.min(slowMinWidth, clock.cardRect.width)
            slowMaxHomeZoom = Math.max(slowMaxHomeZoom, shell.homeZoom)
            wait(16)
        }
        verify(slowMinWidth >= shell.appIconSize - 0.5, "Slow close does not dip below icon size: " + slowMinWidth)
        verify(slowMaxHomeZoom <= 1.002, "Slow close does not overshoot Home zoom: " + slowMaxHomeZoom)
        settled("clock"); settled("home")
        // A fast close may settle the exiting app elastically, but must not
        // transfer that bounce to the surrounding Home sheet.
        click("clockApp"); settled("clock")
        verify(shell.beginGesture("home"))
        shell.gestureDistance = 140
        const clockTarget = shell.iconPoint("clock")
        shell.commitGesture(2400, 0)
        let minWidth = 999, minHeight = 999, minY = 999, maxHomeZoom = 0
        for (let i = 0; i < 80 && (clock.running || shell.motionFor("home").running); ++i) {
            minWidth = Math.min(minWidth, clock.cardRect.width)
            minHeight = Math.min(minHeight, clock.cardRect.height)
            minY = Math.min(minY, clock.screenCentre.y)
            maxHomeZoom = Math.max(maxHomeZoom, shell.homeZoom)
            wait(16)
        }
        verify(minWidth <= shell.appIconSize + 0.5 && minWidth > shell.appIconSize * 0.90,
               "Fast close settles gently near icon size without a pronounced depth dip: " + minWidth)
        fuzzyCompare(minHeight, minWidth, 1.5, "Backwards depth dip stays square, not vertically squashed")
        verify(minY >= clockTarget.y - 0.5, "Icon does not shoot upward past its slot: " + minY + " vs " + clockTarget.y)
        verify(maxHomeZoom <= 1.002,
               "Fast close must not bounce the Home sheet past its resting scale: " + maxHomeZoom)
        settled("clock"); settled("home")
    }

    function test_appExitDoesNotBounceHomeSheet_data() {
        return [{ tag: "upward", kind: "home", speed: 2400, lateral: 0 },
                { tag: "diagonal", kind: "home", speed: 4000, lateral: 3000 },
                { tag: "edge-back", kind: "back", speed: 4000, lateral: 0 }]
    }
    function test_appExitDoesNotBounceHomeSheet(data) {
        unlock()
        shell.reducedMotion = false
        click("clockApp"); settled("clock"); settled("home")
        verify(shell.beginGesture(data.kind))
        shell.gestureDistance = 140
        shell.commitGesture(data.speed, data.lateral)
        const home = findChild(shell, "homeMotion")
        let previous = shell.homeZoom
        for (let i = 0; i < 100 && home.running; ++i) {
            wait(16)
            const current = shell.homeZoom
            verify(current <= 1.002, "Home sheet must not overshoot: " + current)
            verify(current >= previous - 0.002, "Home sheet must not rebound: " + previous + " -> " + current)
            previous = current
        }
        settled("home"); settled("clock")
        fuzzyCompare(shell.homeZoom, 1, 0.001)
    }

    function test_notificationCoverSheet() {
        unlock(); shell.reducedMotion = false
        // Real unlock leaves lockMotion.offset at -height; pulling down the
        // notification panel must still track the finger 1:1 from y = -height.
        shell.demoLock(); settled("lock")
        drag(180, 700, 0, -300, 8)
        compare(shell.page, "home")
        settled("home"); settled("lock")
        click("notesApp"); settled("notes")
        // Swiping down from the top (not the left part) pulls the lock screen down.
        drag(260, 10, 0, 200, 8, false)
        compare(shell.gesture, "notify")
        const lock = findChild(shell, "lockMotion")
        fuzzyCompare(lock.shownY, -shell.height + 200, 2, "Notification panel follows the finger 1:1: " + lock.shownY)
        mouseRelease(shell, 260, 210)
        compare(shell.page, "lock"); compare(shell.coverReturn, "notes")
        settled("lock")
        verify(findChild(shell, "notification_1").visible, "Notifications show on the cover sheet")
        // Tap the stack to fan it out, swipe one away.
        const count = shell.notifications.length
        mouseClick(findChild(shell, "notification_1"))
        verify(shell.notesExpanded)
        const n = findChild(shell, "notification_1")
        const p = n.mapToItem(shell, 40, 32)
        drag(p.x, p.y, 220, 0, 6)
        tryVerify(() => shell.notifications.length === count - 1, 2000, "Swiped notification is dismissed")
        // Swiping up returns to the app that was open, not home.
        drag(180, 700, 0, -300, 8)
        compare(shell.page, "notes", "Swipe up returns to the covered app")
        compare(shell.coverReturn, "")
        settled("notes"); settled("lock")
        // Pulling down a second time still tracks the finger immediately.
        drag(260, 10, 0, 180, 6, false)
        compare(shell.gesture, "notify")
        fuzzyCompare(lock.shownY, -shell.height + 180, 2, "Second pull follows the finger 1:1: " + lock.shownY)
        mouseRelease(shell, 260, 190)
        settled("lock")
        drag(180, 700, 0, -300, 8)
        settled("notes"); settled("lock")
        // The left part of the top edge still opens the control center.
        drag(60, 10, 0, 120, 5)
        compare(shell.page, "quick")
    }
    function test_circleToSearch() {
        unlock(); shell.reducedMotion = false
        const pill = findChild(shell, "homePill")
        verify(pill.width <= 100 && pill.height <= 4, "Compact home bar: " + pill.width + "x" + pill.height)
        // Long-press the home bar: the screen freezes for drawing.
        mousePress(shell, 180, shell.height - 12); wait(600); mouseRelease(shell, 180, shell.height - 12)
        compare(shell.searchMode, "draw")
        compare(shell.page, "home", "Long-press is not a tap-home")
        verify(findChild(shell, "circleSearch").visible)
        // Circle the clock icon.
        const c = shell.iconPoint("clock"), r = 40
        mousePress(shell, c.x + r, c.y)
        for (let a = 0.3; a <= 6.6; a += 0.3) mouseMove(shell, c.x + r * Math.cos(a), c.y + r * Math.sin(a))
        mouseRelease(shell, c.x + r, c.y + 4)
        compare(shell.searchMode, "result")
        const sel = shell.searchRect
        verify(sel.x < c.x && sel.x + sel.width > c.x && sel.y < c.y && sel.y + sel.height > c.y, "Selection encloses the circled icon")
        const sheet = findChild(shell, "searchSheet")
        tryVerify(() => sheet.y < shell.height - sheet.height * 0.9, 1500, "Sheet springs up")
        // On-device search filters apps.
        findChild(shell, "searchQuery").text = "clo"
        wait(20)
        verify(findChild(shell, "searchResult_clock") !== null)
        compare(findChild(shell, "searchResult_settings"), null)
        mouseClick(findChild(shell, "searchResult_clock"))
        compare(shell.page, "clock")
        tryCompare(shell, "searchMode", "", 1500)
        settled("clock")
        // A tiny tap-sized stroke cancels; Escape also closes.
        shell.startCircleSearch(); compare(shell.searchMode, "draw")
        mouseClick(shell, 100, 300)
        tryCompare(shell, "searchMode", "", 1500)
        shell.startCircleSearch(); keyClick(Qt.Key_Escape)
        tryCompare(shell, "searchMode", "", 1500)
        compare(shell.page, "clock", "Escape closes search, not the app")
    }
    function test_gnomeTopBar() {
        compare(findChild(shell, "topBar").visible, false, "No top bar on the lock screen")
        unlock()
        const bar = findChild(shell, "topBar")
        verify(bar.visible)
        compare(bar.width, shell.width, "Full-width bar")
        compare(findChild(shell, "topBarClock").text, Qt.formatDate(shell.now, "ddd d MMM") + "  " + shell.timeText, "Weekday, date and time")
        compare(findChild(shell, "activitiesButton"), null, "No app drawer button")
        compare(findChild(shell, "appsPage"), null, "No app drawer")
        const status = findChild(shell, "quickButton")
        verify(status.x < 10, "Status icons sit on the left: " + status.x)
        const clock = findChild(shell, "topBarClock")
        verify(clock.mapToItem(shell, clock.width, 0).x > shell.width - 20, "Clock sits on the right")
        // Ink follows the background: light over the wallpaper, dark over a light app.
        compare(shell.chromeInk, shell.nightInk)
        click("settingsApp"); settled("settings")
        compare(shell.chromeInk, shell.foreground)
        shell.goHome(); settled("home")
        click("quickButton"); compare(shell.page, "quick")
        click("quickButton"); compare(shell.page, "home", "Status menu toggles quick settings")
        // Swiping up on home does nothing now.
        drag(180, 460, 0, -200, 8)
        compare(shell.page, "home"); compare(shell.gesture, "")
    }
    function test_terminalApp() {
        unlock()
        click("terminalApp"); compare(shell.page, "terminal")
        verify(findChild(shell, "terminalFallback").visible, "Disabled terminal explains itself")
        compare(findChild(shell, "terminalLoader").active, false, "No shell process is started")
        keyClick(Qt.Key_Escape); compare(shell.page, "home", "Escape works when no shell is running")
    }
    function test_userWallpaper() {
        const wall = findChild(shell, "wallpaperImage")
        compare(shell.customWallpaper, false)
        compare(wall.focusX, 0.48)
        shell.wallpaperSource = Qt.resolvedUrl("../qml/assets/mountain-mist.svg")
        shell.wallpaperFocus = 0.9
        verify(shell.customWallpaper)
        tryCompare(wall, "status", Image.Ready)
        verify(wall.x <= 0 && wall.x + wall.width >= shell.width, "Wallpaper always covers the screen")
        verify(findChild(shell, "wallpaperCredit").text.indexOf("mountain-mist.svg") >= 0, "About credits the user's image")
        shell.wallpaperSource = Qt.resolvedUrl("missing-wallpaper.png")
        tryCompare(shell, "wallpaperBroken", true)
        compare(shell.customWallpaper, false, "A broken file falls back to the bundled image")
        verify(findChild(shell, "wallpaperCredit").text.indexOf("Think Different") >= 0)
        verify(findChild(shell, "wallpaperImage").source.toString().endsWith("think-different.jpg"))
    }

    // ---- Widgets and springboard ----
    function test_widgetsAreLiveAndOpenApps() {
        unlock(); settled("home")
        const cw = findChild(shell, "homeWidget_clock")
        verify(cw && cw.visible, "Clock widget on home")
        const hand = findChild(cw, "widgetSecondHand")
        compare(hand.rotation, shell.now.getSeconds() * 6)
        verify(findChild(shell, "homeWidget_calendar").visible)
        verify(findChild(shell, "homeWidget_weather").width > 250, "Weather is a medium widget")
        mouseClick(cw, cw.width / 2, cw.height / 2)
        compare(shell.page, "clock")
        shell.goHome(); settled("home")
        const ww = findChild(shell, "homeWidget_weather")
        const weather = findChild(shell, "weatherView")
        const weatherFace = findChild(ww, "homeWidgetFace_weather")
        compare(weatherFace.temp, weather.temp)
        compare(weatherFace.hourly.length, weather.hourly.length)
        for (let i = 0; i < weatherFace.hourly.length; ++i) {
            compare(weatherFace.hourly[i].temp, weather.hourly[i].temp)
            compare(weatherFace.hourly[i].cond, weather.hourly[i].cond)
        }
        compare(findChild(cw, "widgetSurface").color, "#000000")
        mouseClick(ww, 30, 30)
        compare(shell.page, "weather")
        shell.goHome(); settled("home")
    }
    function test_widgetLaunchClosesBackIntoWidget() {
        unlock(); settled("home")
        const cw = findChild(shell, "homeWidget_clock")
        const m = findChild(shell, "clockMotion")
        const c = cw.mapToItem(shell, cw.width / 2, cw.height / 2)
        mouseClick(cw, cw.width / 2, cw.height / 2)
        compare(shell.page, "clock")
        compare(m.launchItem, cw)
        shell.goHome()
        compare(m.launchItem, cw, "closing aims at the widget")
        verify(Math.abs(m.launchPoint.x - c.x) < 1 && Math.abs(m.launchPoint.y - c.y) < 1, "aimed at widget centre")
        tryVerify(() => !m.running, 4000)
        verify(Math.abs(m.cardRect.width - cw.width) < 2 && Math.abs(m.cardRect.height - cw.height) < 2, "card shrank to widget size")
        // From the icon it closes into the icon again.
        const tile = findChild(shell, "clockApp")
        shell.launchFrom("clock", null)
        compare(m.launchItem, null)
        shell.goHome(); settled("home")
        compare(m.launchItem, null)
        verify(tile.visible)
    }
    function test_closeAimsAtIconNotCentre() {
        unlock(); settled("home")
        const t = findChild(shell, "weatherApp")
        const c = t.mapToItem(shell, t.iconCenter.x, t.iconCenter.y)
        mouseClick(t, t.width / 2, 30)
        compare(shell.page, "weather"); settled("weather")
        shell.goHome()
        const m = findChild(shell, "weatherMotion")
        verify(Math.abs(m.launchPoint.x - c.x) < 1 && Math.abs(m.launchPoint.y - c.y) < 1,
               "closes into its icon at " + c + ", not " + m.launchPoint)
        settled("home")
    }
    function test_clockTimerPostsBanner() {
        unlock()
        const clock = findChild(shell, "clockView")
        const before = shell.notifications.length
        clock.timerFinished("Timer done")
        compare(shell.notifications.length, before + 1)
        compare(shell.badgeCount("clock"), shell.notifications.filter(n => n.app === "clock").length)
        verify(findChild(shell, "clockBadge").visible, "Clock icon shows a badge")
        compare(findChild(shell, "banner").visible, true)
        shell.dismissNotification(shell.notifications[0].key)
    }
    function test_stopwatchRuns() {
        shell.openPage("home"); shell.openPage("clock")
        const clock = findChild(shell, "clockView")
        clock.tab = "stopwatch"
        clock.watchToggle(); wait(150); clock.watchToggle()
        verify(clock.watchMs >= 100, "Stopwatch counted: " + clock.watchMs)
        clock.watchLapOrReset()
        compare(clock.watchMs, 0)
        clock.startTimer(1)
        verify(clock.timerRunning)
        verify(clock.timerRemaining <= 60000 && clock.timerRemaining > 50000)
        clock.timerCancel()
        verify(!clock.timerActive)
    }
    function test_calendarAddEventFeedsWidget() {
        shell.openPage("home"); shell.openPage("calendar")
        const view = findChild(shell, "calendarView")
        view.goToday()
        view.addEvent("Dentist", "08:00")
        const k = Qt.formatDate(shell.now, "yyyy-MM-dd")
        verify(shell.calendarEvents[k].some(e => e.title === "Dentist"))
        view.removeEvent(shell.calendarEvents[k].findIndex(e => e.title === "Dentist"))
        verify(!shell.calendarEvents[k] || !shell.calendarEvents[k].some(e => e.title === "Dentist"))
        const m = view.month
        view.shiftMonth(1)
        compare(view.month, (m + 1) % 12)
    }
    function test_editModeRemoveAndRestore() {
        unlock(); settled("home")
        const about = findChild(shell, "aboutApp")
        shell.showQuickActions("about", "", about)
        verify(findChild(shell, "qa_removeapp") !== null)
        shell.runQuickAction("edit")
        verify(shell.homeEditing)
        const minus = findChild(shell, "aboutRemove")
        verify(minus.visible)
        mouseClick(minus, minus.width / 2, minus.height / 2)
        verify(!about.visible, "About removed from home")
        verify(shell.homeOrder.indexOf("about") < 0)
        compare(shell.iconPoint("about"), Qt.point(shell.width / 2, shell.height / 2))
        shell.removeHomeItem("w:clock")
        verify(findChild(shell, "homeWidget_clock") === null)
        shell.addHomeItem("w:clock", true); shell.addHomeItem("about", false)
        verify(about.visible)
        verify(findChild(shell, "homeWidget_clock") !== null)
        // Reorder: drop About on the Clock icon's cell.
        const clock = findChild(shell, "clockApp")
        shell.dropHomeItem("about", Qt.point(clock.x + 10, clock.y + 10))
        verify(shell.homeOrder.indexOf("about") < shell.homeOrder.indexOf("clock"), shell.homeOrder.join())
        keyClick(Qt.Key_Escape)
        verify(!shell.homeEditing)
    }
    function test_quickActionTimer() {
        unlock(); settled("home")
        shell.showQuickActions("clock", "", findChild(shell, "clockApp"))
        shell.runQuickAction("timer5")
        compare(shell.page, "clock")
        const clock = findChild(shell, "clockView")
        verify(clock.timerRunning)
        clock.timerCancel()
    }
    function test_seamlessEngineLayeringBlurAndCloseCorners() {
        unlock(); shell.reducedMotion = false
        // 1. Launching from App Library keeps the app above the launcher/search
        // bar and never blurs the launching app with launcherReveal.
        shell.openLauncher("drawer", 0)
        tryCompare(shell, "launcherReveal", 1, 2000)
        const sIcon = findChild(shell, "drawerApp_settings")
        mouseClick(sIcon, sIcon.width / 2, sIcon.height / 2)
        wait(40)
        const settingsCard = findChild(shell, "settingsPage")
        const bar = findChild(shell, "launcherBar")
        verify(settingsCard.z > bar.z, "Launching app sits above the launcher search bar")
        compare(shell.controlCenterBlur, 0, "Launcher reveal does not blur the launching app")
        compare(settingsCard.layer.enabled, false, "Launching app is not blurred by launcherReveal")
        settled("settings")
        // 2. Closing via goHome rounds corners immediately and stays above the Home search pill.
        shell.goHome()
        wait(60)
        const settingsMotion = findChild(shell, "settingsMotion")
        verify(settingsMotion.cardRadius > 6, "Closing card rounds corners immediately: " + settingsMotion.cardRadius)
        verify(settingsCard.z > bar.z, "Closing app stays above the Home search pill")
        settled("settings"); settled("home")
        // Moving pages while an app is closing: the flying card rides with the
        // page's horizontal shift and lands cleanly on the moved icon.
        click("clockApp"); settled("clock")
        shell.goHome()
        wait(40)
        const clockMotion = findChild(shell, "clockMotion")
        verify(clockMotion.active && clockMotion.running, "Clock card is mid-close")
        const xBeforePage = clockMotion.screenCentre.x
        // Drag Home sideways toward Today View while Clock is still flying home.
        drag(60, 300, 140, 0, 5, false)
        const shift = shell.pagerShift
        verify(shift > 80, "Home page moved sideways: " + shift)
        verify(clockMotion.livePagerDelta > 80, "Closing app tracks the live page shift: " + clockMotion.livePagerDelta)
        verify(clockMotion.screenCentre.x > xBeforePage + 40,
               "Closing app card moves sideways with the page: " + xBeforePage + " -> " + clockMotion.screenCentre.x)
        mouseRelease(shell, 200, 300)
        settled("clock"); settled("home")
        // Swipe back to Home cleanly.
        if (findChild(shell, "todayView").x > -shell.width / 2) {
            drag(300, 300, -220, 0, 8, true)
            tryVerify(() => findChild(shell, "todayView").x < -shell.width + 20, 3000)
        }
    }
    function test_closePathReturnsDirectlyFromReleasePosition() {
        function maxVertDeviation(app, dist, dx) {
            shell.reducedMotion = true
            shell.openPage("home")
            shell.openPage(app, shell.iconPoint(app))
            const m = shell.motionFor(app)
            tryCompare(m, "running", false, 1000)
            shell.reducedMotion = false
            verify(shell.beginGesture("home"))
            shell.gestureDistance = dist
            shell.gestureDx = dx
            shell.commitGesture(400, 0)
            const p0x = m.screenCentre.x, p0y = m.screenCentre.y
            const p1 = m.launchPoint
            let maxDev = 0
            for (let i = 0; i < 35 && m.running; ++i) {
                const cx = m.screenCentre.x, cy = m.screenCentre.y
                if (Math.abs(p1.x - p0x) > 5) {
                    const tx = Math.max(0, Math.min(1, (cx - p0x) / (p1.x - p0x)))
                    const dev = cy - (p0y + (p1.y - p0y) * tx)
                    if (Math.abs(dev) > Math.abs(maxDev)) maxDev = dev
                } else {
                    const devX = cx - p0x
                    if (Math.abs(devX) > Math.abs(maxDev)) maxDev = devX
                }
                wait(16)
            }
            settled(app); settled("home")
            return maxDev
        }
        // 1. Middle icon released in the middle -> straight path.
        verify(Math.abs(maxVertDeviation("notes", 120, 0)) < 0.5, "Middle icon follows a straight path")
        // Top and bottom destinations use the same direct depth-first return,
        // regardless of whether the release was above or below the icon.
        const topCurve = maxVertDeviation("clock", 80, 20)
        verify(Math.abs(topCurve) < 1, "Top icon returns directly without a swoop: " + topCurve)
        const bottomDown = maxVertDeviation("settings", 140, 20)
        verify(Math.abs(bottomDown) < 1, "Bottom icon returns directly without a swoop: " + bottomDown)
        const topFromAbove = maxVertDeviation("clock", 320, 40)
        verify(Math.abs(topFromAbove) < 1, "High release returns directly without a swoop: " + topFromAbove)
    }
    function test_fastSwipeProducesElasticOvershoot() {
        unlock(); settled("home")
        shell.reducedMotion = false
        // 1. Fast pull-down on notification center carries velocity past 0 and settles back.
        verify(shell.beginGesture("notify"))
        shell.gestureDistance = 260
        shell.commitGesture(2600, 0)
        const lock = findChild(shell, "lockMotion")
        let maxOffset = -999
        for (let i = 0; i < 45 && lock.running; ++i) {
            maxOffset = Math.max(maxOffset, lock.offset)
            wait(16)
        }
        verify(maxOffset > 2, "Fast notification pull overshoots slightly before settling: " + maxOffset)
        settled("lock")
        drag(180, 700, 0, -300, 8)
        settled("home"); settled("lock")
        // 2. Fast pull-down on control center overshoots ccReveal past 1 before settling.
        verify(shell.beginGesture("pull"))
        shell.gestureDistance = 120
        shell.commitGesture(2200, 0)
        let maxCc = 0
        for (let i = 0; i < 45; ++i) {
            maxCc = Math.max(maxCc, shell.ccReveal)
            wait(16)
        }
        verify(maxCc > 1.01, "Fast control center pull overshoots subtly past 1: " + maxCc)
        settled("quick")
        shell.goHome(); settled("home"); settled("quick")
        // 3. Fast swipe into Search overshoots launcherReveal subtly past 1 before settling.
        shell.openLauncher("search", 10)
        let maxLauncher = 0
        for (let i = 0; i < 45; ++i) {
            maxLauncher = Math.max(maxLauncher, shell.launcherReveal)
            wait(16)
        }
        verify(maxLauncher > 1.01, "Fast search swipe overshoots subtly past 1: " + maxLauncher)
        shell.closeLauncher(); tryCompare(shell, "launcherMode", "", 2000)
    }
    function test_todayViewPager() {
        unlock(); settled("home")
        shell.reducedMotion = false
        const bar = findChild(shell, "launcherBar")
        verify(bar.visible && bar.x > 0 && bar.x < shell.width, "Home search pill sits on Home")
        drag(60, 300, 200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x > -2 && findChild(shell, "todayView").x < 40, 3000)
        verify(findChild(shell, "todayWidget_notes").visible)
        tryVerify(() => !bar.visible || bar.opacity < 0.01 || bar.x >= shell.width, 1000,
                  "Home search pill does not stay over Today View")
        drag(300, 300, -200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x < -shell.width + 20, 3000)
        tryVerify(() => bar.visible && bar.opacity > 0.99 && bar.x > 0 && bar.x < shell.width, 1000,
                  "Home search pill returns with Home")
    }
    function test_lockFlashlight() {
        compare(shell.page, "lock")
        const before = shell.flashDemo
        click("lockFlashlight")
        compare(shell.flashDemo, !before)
        shell.flashDemo = false
    }
}
