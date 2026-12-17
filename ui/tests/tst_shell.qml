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
        const initial = tile.background.color.toString()
        tile.toggle(); tile.clicked()
        compare(shell.bluetoothDemo, true)
        wait(40)
        verify(tile.background.color.toString() !== initial && tile.background.color.toString() !== shell.blue.toString(), "Toggle color interpolates: " + tile.background.color)
        shell.reducedMotion = true
        compare(tile.scale, 1)
        compare(tile.background.color, shell.blue, "Reduced motion completes in-flight feedback")
    }
    function test_animatedAppearance() {
        shell.reducedMotion = false
        const panel = findChild(shell, "lockAppearancePanel")
        panel.open()
        wait(60)
        verify(panel.visible && !panel.opened, "Popup has a real native entrance")
        verify(panel.opacity > 0 && panel.opacity < 1)
        shell.reducedMotion = true
        tryCompare(panel, "opened", true)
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
        tryCompare(panel, "opened", true)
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
    function test_iconHidesUnderCardAndLandsWithBounce() {
        shell.reducedMotion = false
        shell.openPage("home"); settled("home")
        const tile = findChild(shell, "clockApp")
        click("clockApp")
        const motion = findChild(shell, "clockMotion")
        wait(60)
        verify(tile.cover > 0.99, "The launched icon hides while its card is out: " + tile.cover)
        // Position and size ride separate springs (decoupled, iOS-like arc).
        verify(Math.abs(motion.morphPos - motion.morph) > 0.001, "Position and size springs differ mid-flight")
        settled("clock")
        shell.goHome()
        // Sample the whole landing (dip, then overshoot past 1, then settle)
        // without stopping early, so both extremes get captured.
        let minScale = 1, maxScale = 1
        const face = tile.contentItem.children[0]
        for (let i = 0; i < 100; ++i) {
            wait(16)
            minScale = Math.min(minScale, face.scale)
            maxScale = Math.max(maxScale, face.scale)
        }
        verify(minScale < 1 && minScale > 0.98, "Reference landing has only a subtle dip: min scale " + minScale)
        verify(maxScale > 1, "Icon springs past 1 with a slight overshoot after the dip: max scale " + maxScale)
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
        verify(shell.openingCornerRadius(0.85, start) > start,
               "Corners zoom with the app rather than flattening early")
        fuzzyCompare(shell.openingCornerRadius(0.9, start), start + (shell.displayRadius - start) * 0.9, 0.001)
        verify(shell.openingCornerRadius(0.95, start) > 0)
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
        compare(face.parent, card, "Icon artwork is not clipped by the app-body corner mask")
        const tile = shell.iconPoint("notes")
        wait(40)
        verify(motion.morph > 0 && motion.morph < 1, "Intermediate morph: " + motion.morph)
        fuzzyCompare(card.faceOpacity + card.fill, 1, 0.001,
                     "Icon fade and app reveal use a single complementary handoff")
        verify(card.radius > 0, "Launching app retains rounded corners while growing")
        verify(card.width < shell.width && card.width >= shell.appIconSize, "Card is between icon and full size: " + card.width)
        verify(card.height / card.width > 1.8,
               "App resolves tall proportions early, as in the iOS reference")
        verify(card.y >= -0.5 && card.y + card.height <= shell.height + 0.5,
               "Both ends stay inside the display during the tall-card reveal")
        const body = findChild(shell, "notesBody")
        const appContent = body.children[0]
        fuzzyCompare(appContent.y, (card.height - shell.height * appContent.scale) / 2, 0.001,
                     "Top and bottom crop remain mirrored")
        verify(Math.abs(card.x + card.width / 2 - tile.x) < 60, "Card grows out of the icon position")
        // Home zooms around the tapped icon, and the wallpaper dims in parallel.
        fuzzyCompare(shell.homeOrigin.x, tile.x, 0.5)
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
        const wall = findChild(shell, "wallpaperImage")
        verify(shell.homeDepth > 0)
        compare(wall.scale, 1, "Wallpaper stays still while the icons zoom")
        mouseMove(shell, 20, 20); wait(100)
        compare(wall.transform.length, 0, "No pointer parallax on the wallpaper")
        settled("home")
        for (const app of apps) { tryCompare(app, "opacity", 1, 1000); tryCompare(app.transform[0], "x", 0, 1500) }
        compare(wall.scale, 1)
        // Opening an app dives the home screen toward the viewer.
        shell.openPage("clock"); wait(60)
        verify(findChild(shell, "homeMotion").zoom > 1, "Home zooms in behind a launching app")
        settled("clock")
        shell.reducedMotion = true
        shell.goHome()
        compare(findChild(shell, "homeMotion").zoom, 1)
        compare(apps[0].opacity, 1)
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
    function test_closeShrinksBeforeIconPlacement() {
        unlock(); settled("home")
        shell.openPage("notes"); settled("notes")
        shell.reducedMotion = false
        shell.goHome()
        const motion = findChild(shell, "notesMotion")
        wait(120)
        verify(motion.morphPos - motion.morph > 0.15,
               "Size must lead icon placement: size " + motion.morph + " position " + motion.morphPos)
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
        verify(findChild(shell, "settingsApp").transform[0].x < 0, "Home icons converge with the finger")
        const before = clock.screenCentre, widthBefore = clock.cardRect.width * clock.shownZoom
        mouseRelease(shell, 220, 628)
        compare(shell.page, "home")
        compare(shell.gesture, "")
        const after = clock.screenCentre
        verify(Math.hypot(after.x - before.x, after.y - before.y) < 1, "Card is handed off where it is on screen, no jump")
        fuzzyCompare(clock.cardRect.width * clock.shownZoom, widthBefore, 1, "Card keeps its on-screen size at release")
        // It then heads straight for its icon: every sample lies on the line
        // from the release point to the icon, never above or beside it.
        const goal = shell.iconPoint("clock")
        for (let i = 0; i < 12; ++i) {
            wait(16)
            const c = clock.screenCentre
            const cross = (goal.x - before.x) * (c.y - before.y) - (goal.y - before.y) * (c.x - before.x)
            verify(Math.abs(cross) / Math.hypot(goal.x - before.x, goal.y - before.y) < 3,
                   "Card travels straight to its icon: off line by " + (cross / Math.hypot(goal.x - before.x, goal.y - before.y)).toFixed(1))
            verify(c.y >= before.y - 0.5, "Card never rises above where it was released: " + c.y)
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
        let handed = false, maxY = 0, sx = 0, sy = 0
        for (let i = 0; i < 90; ++i) {
            if (!handed && tile.cover === 0) {
                handed = true
                const c = clock.screenCentre, home = tile.mapToItem(shell, tile.iconCenter.x, tile.iconCenter.y)
                // Sampled every 16 ms, so the icon may already be a frame on.
                fuzzyCompare(shift.x, c.x - home.x, 4, "Icon starts where the card is (x)")
                fuzzyCompare(shift.y, c.y - home.y, 4, "Icon starts where the card is (y)")
                verify(Math.hypot(shift.x, shift.y) > 0.5, "The card was still short of its slot when handed over")
                sx = shift.x; sy = shift.y
            }
            if (!handed) compare(clock.cardOpacity, 1, "Card stays solid until the hand-off")
            // Overshoot: how far past the slot it goes, along its approach.
            if (handed) maxY = Math.max(maxY, -(shift.x * sx + shift.y * sy) / Math.hypot(sx, sy))
            wait(16)
        }
        verify(handed, "The icon took over")
        // It was travelling downward, so it carries on just past its slot.
        verify(maxY > 0.1 && maxY < 6, "Small overshoot along the direction of travel: " + maxY)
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
        // A launch is critically damped: it fills the screen without growing
        // past it (overshoot beyond the display read as a wobble).
        click("clockApp")
        const clock = findChild(shell, "clockMotion")
        let peak = 0
        for (let i = 0; i < 50 && clock.running; ++i) { peak = Math.max(peak, clock.morph); wait(16) }
        verify(peak > 0.99 && peak <= 1.001, "Launch reaches full size without overshoot: " + peak)
        settled("clock")
        compare(clock.morph, 1)
    }

    function test_notificationCoverSheet() {
        unlock(); shell.reducedMotion = false
        click("notesApp"); settled("notes")
        // Swiping down from the top (not the left part) pulls the lock screen down.
        drag(260, 10, 0, 200, 8, false)
        compare(shell.gesture, "notify")
        const lock = findChild(shell, "lockMotion")
        verify(lock.shownY < 0 && lock.shownY > -shell.height, "Lock screen follows the finger down: " + lock.shownY)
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
        verify(findChild(shell, "wallpaperCredit").text.indexOf("Sandra") >= 0)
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
    function test_todayViewPager() {
        unlock(); settled("home")
        shell.reducedMotion = false
        drag(60, 300, 200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x > -2 && findChild(shell, "todayView").x < 40, 3000)
        verify(findChild(shell, "todayWidget_notes").visible)
        drag(300, 300, -200, 0, 8, true)
        tryVerify(() => findChild(shell, "todayView").x < -shell.width + 20, 3000)
    }
    function test_lockFlashlight() {
        compare(shell.page, "lock")
        const before = shell.flashDemo
        click("lockFlashlight")
        compare(shell.flashDemo, !before)
        shell.flashDemo = false
    }
}
