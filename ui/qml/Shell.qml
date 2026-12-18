pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Effects
import "assets/icons/icon-shape.js" as IconShape
import "AppStyle.js" as AppStyle

Rectangle {
    id: root
    objectName: "shell"
    width: 360
    height: 760
    color: "#0b0d12" // dark base: no white flash while blur layers spin up
    property string page: "lock"
    property string previousPage: "home"
    property string fromPage: "lock"
    property var entryOrigin: null
    property bool reducedMotion: false
    property bool largeText: false
    property bool wifiDemo: false
    property bool bluetoothDemo: false
    property bool quietDemo: false
    property bool soundDemo: true
    property bool dataDemo: true
    property bool rotationDemo: false
    property bool eyeDemo: false
    property bool saverDemo: false
    property bool playingDemo: false
    property real volumeDemo: 0.5
    property bool airplaneDemo: false
    property bool flashDemo: false
    property real mediaTime: 42
    readonly property real mediaLength: 214
    // Cover sheet: the lock screen pulled down over a page (not a real lock);
    // swiping it back up returns to that page.
    property string coverReturn: ""
    property bool notesExpanded: false
    property int noteSerial: 3
    property var notifications: [
        { key: 1, app: "clock", title: "Clock", body: "Timer finished · demo", time: "now" },
        { key: 2, app: "notes", title: "Notes", body: "A place for your next idea.", time: "5m ago" },
        { key: 3, app: "about", title: "okemOS", body: "Swipe down from the top for notifications.", time: "1h ago" }]
    function dismissNotification(key) { notifications = notifications.filter(n => n.key !== key); if (notifications.length < 2) notesExpanded = false }
    function openNotification(n) {
        dismissNotification(n.key)
        lockMotion.kick = { offset: -1600 }
        coverReturn = ""; lockDrag = 0
        navigate(n.app)
    }
    // ---- Springboard model ----
    // Home grid order: app names and "w:<kind>" widgets, placed first-fit on a
    // 4-column grid (widgets 2x2 or 4x2). Removing hides; restoring appends.
    property var homeOrder: ["w:clock", "w:calendar", "clock", "calendar", "weather", "about", "w:weather"]
    readonly property var widgetSpans: ({ clock: [2, 2], calendar: [2, 2], weather: [4, 2], notes: [4, 2], upnext: [4, 2], timer: [2, 2], battery: [2, 2] })
    readonly property var widgetApp: ({ clock: "clock", calendar: "calendar", weather: "weather", notes: "notes", upnext: "calendar", timer: "clock", battery: "settings" })
    readonly property var widgetTitles: ({ clock: "Clock", calendar: "Calendar", weather: "Weather", notes: "Notes", upnext: "Up Next", timer: "Timer", battery: "Batteries" })
    readonly property int homeRows: 6
    readonly property var homeLayout: {
        const used = [], out = {}
        for (let r = 0; r < homeRows; ++r) used.push([false, false, false, false])
        for (const id of homeOrder) {
            const span = id.startsWith("w:") ? widgetSpans[id.slice(2)] : [1, 1]
            let placed = false
            for (let r = 0; r + span[1] <= homeRows && !placed; ++r)
                for (let c = 0; c + span[0] <= 4 && !placed; ++c) {
                    let free = true
                    for (let i = 0; i < span[1] && free; ++i)
                        for (let j = 0; j < span[0] && free; ++j) free = !used[r + i][c + j]
                    if (!free) continue
                    for (let i = 0; i < span[1]; ++i) for (let j = 0; j < span[0]; ++j) used[r + i][c + j] = true
                    out[id] = { c: c, r: r, w: span[0], h: span[1] }
                    placed = true
                }
        }
        return out
    }
    readonly property var homeWidgets: homeOrder.filter(id => id.startsWith("w:") && homeLayout[id] !== undefined)
    property bool homeEditing: false
    property real wiggleT: 0
    MotionPulse { active: root.homeEditing && !root.reducedMotion; onFrame: seconds => root.wiggleT += seconds }
    function removeHomeItem(id) { homeOrder = homeOrder.filter(x => x !== id) }
    function addHomeItem(id, front) {
        if (homeOrder.indexOf(id) >= 0) return
        homeOrder = front ? [id].concat(homeOrder) : homeOrder.concat([id])
    }
    // Drop a dragged item on the cell under point p (homeContent coordinates).
    function dropHomeItem(id, p) {
        const c = Math.max(0, Math.min(3, Math.floor(p.x / homeContent.cellW)))
        const r = Math.max(0, Math.min(homeRows - 1, Math.floor(p.y / homeContent.cellH)))
        let hit = ""
        for (const k in homeLayout) {
            const L = homeLayout[k]
            if (k !== id && c >= L.c && c < L.c + L.w && r >= L.r && r < L.r + L.h) hit = k
        }
        const rest = homeOrder.filter(x => x !== id)
        if (hit === "") { homeOrder = rest.concat([id]); return }
        const i = rest.indexOf(hit)
        rest.splice(homeOrder.indexOf(id) > homeOrder.indexOf(hit) ? i : i + 1, 0, id)
        homeOrder = rest
    }
    function badgeCount(app) { return notifications.filter(n => n.app === app).length }
    // Calendar events shared by the Calendar app and widgets (session only;
    // the two seeds are labelled demo).
    property var calendarEvents: {
        const d = new Date(), t = new Date(d.getTime() + 86400000), e = {}
        e[Qt.formatDate(d, "yyyy-MM-dd")] = [{ time: "17:30", title: "Demo: Try the widgets" }]
        e[Qt.formatDate(t, "yyyy-MM-dd")] = [{ time: "09:00", title: "Demo: Morning walk" }]
        return e
    }
    // Opens an app from a widget/menu: grows from `item` (or its icon).
    function launchFrom(app, item) {
        const t = tileFor(app)
        const placed = onHome(app)
        const m = motionFor(app)
        if (!m || !m.fromIcon || !m.active) launchTile = item || !placed ? null : t
        const p = item ? item.mapToItem(root, item.width / 2, item.height / 2) : placed ? iconPoint(app) : Qt.point(width / 2, height / 2)
        openPage(app, p, item)
    }
    // Banner: drops from the top over anything for ~4 s; also kept in
    // Notifications. Tap opens the app, flick up dismisses.
    property var banner: ({ app: "", title: "", body: "" })
    function postBanner(app, title, body) {
        notifications = [{ key: Date.now(), app: app, title: title, body: body, time: "now" }].concat(notifications)
        banner = { app: app, title: title, body: body }
        bannerSpring.go(1, null, 0.42, 1)
        bannerTimer.restart()
    }
    Spring { id: bannerSpring; precision: 0.001 }
    Timer { id: bannerTimer; interval: 4200; onTriggered: bannerSpring.go(0, null, 0.34, 1) }
    // Home pager: 0 = Today View (left), 1 = home grid.
    Spring { id: pagerSpring; value: 1; target: 1; precision: 0.0008 }
    readonly property real pagerShift: width * (1 - pagerSpring.value)
    // Long-press menu (app or widget).
    property string qaApp: ""
    property string qaWidget: ""
    property rect qaRect: Qt.rect(0, 0, 0, 0)
    Spring { id: qaSpring; precision: 0.001; onRested: if (target === 0) { root.qaApp = ""; root.qaWidget = "" } }
    function showQuickActions(app, widget, item) {
        const p = item.mapToItem(root, 0, 0)
        qaRect = Qt.rect(p.x, p.y, item.width, item.height)
        qaApp = app; qaWidget = widget
        qaSpring.jump(0); qaSpring.go(1, null, 0.36, 1)
    }
    function hideQuickActions() { if (qaApp !== "" || qaWidget !== "") { qaSpring.go(0, null, 0.24, 1); root.forceActiveFocus() } }
    function quickActionsFor(app, widget) {
        const a = []
        if (widget === "") {
            if (app === "clock") a.push({ id: "timer5", title: "Start 5-Minute Timer", symbol: "clock" }, { id: "stopwatch", title: "Stopwatch", symbol: "clock" })
            if (app === "notes") a.push({ id: "newnote", title: "New Note", symbol: "notes" })
            if (app === "calendar") a.push({ id: "today", title: "Today", symbol: "calendar" })
            if (app === "weather") a.push({ id: "open", title: "Demo City", symbol: "weather" })
            if (app === "settings") a.push({ id: "largetext", title: largeText ? "Normal Text" : "Larger Text", symbol: "settings" })
        }
        a.push({ id: "edit", title: "Edit Home Screen", symbol: "grid" })
        if (widget !== "") a.push({ id: "removewidget", title: "Remove Widget", symbol: "remove", danger: true })
        else if (homeOrder.indexOf(app) >= 0) a.push({ id: "removeapp", title: "Remove App", symbol: "remove", danger: true })
        return a
    }
    function runQuickAction(id) {
        const app = qaApp, widget = qaWidget
        hideQuickActions()
        if (id === "edit") { homeEditing = true; return }
        if (id === "removewidget") { removeHomeItem("w:" + widget); return }
        if (id === "removeapp") { removeHomeItem(app); return }
        if (id === "largetext") { largeText = !largeText; return }
        if (id === "timer5") { clockView.tab = "timer"; clockView.startTimer(5) }
        if (id === "stopwatch") clockView.tab = "stopwatch"
        if (id === "newnote") note = "\n\n" + note
        if (id === "today") calendarView.goToday()
        launchFrom(app, null)
    }
    property color accent: "#86dfed"
    // Home wallpaper: the user's own image file (set by main.cpp from
    // --wallpaper or ~/.config/okemos/shell.conf), else the bundled CC image.
    property url wallpaperSource
    property real wallpaperFocus: 0.5
    property bool wallpaperBroken: false
    readonly property bool customWallpaper: wallpaperSource.toString() !== "" && !wallpaperBroken
    // The Terminal app starts a real shell (qmltermwidget) when opened.
    property bool allowTerminal: true
    // Original full-colour artwork with one shared continuous-corner mask.
    readonly property real appIconSize: 62
    // Rounded floating app cards and the icon's circular-equivalent radius.
    readonly property real displayRadius: 48
    readonly property real iconCornerRadius: appIconSize * IconShape.cornerRadiusRatio
    function openingCornerRadius(progress, startRadius) {
        const m = Math.max(0, Math.min(1, progress))
        const t = Math.max(0, Math.min(1, (m - 0.85) / 0.15))
        return startRadius * (1 - t * t * (3 - 2 * t))
    }
    readonly property var appIcons: ({
        settings: { glyph: "settings", top: "#a7adb8", bottom: "#626875" },
        notes: { glyph: "notes", top: "#ffd75e", bottom: "#ff9f0a" },
        terminal: { glyph: "terminal", top: "#3a3d46", bottom: "#0c0d10" },
        clock: { glyph: "clock", top: "#64b5ff", bottom: "#0a64e8" },
        about: { glyph: "info", top: "#c38bff", bottom: "#7b3fe4" },
        calendar: { glyph: "calendar", top: "#ffffff", bottom: "#f2f2f2" },
        weather: { glyph: "weather", top: "#5ab0ff", bottom: "#1e6fd9" } })
    property var iconOverrides: ({})
    property Item entryFace: null
    function iconSource(app) { return appPages.indexOf(app) >= 0 ? (iconOverrides[app] || Qt.resolvedUrl("assets/icons/" + app + ".svg")) : "" }
    function renderedBounds(item) {
        const a = item.mapToItem(root, 0, 0), b = item.mapToItem(root, item.width, item.height)
        return Qt.rect(a.x, a.y, b.x - a.x, b.y - a.y)
    }
    onReducedMotionChanged: if (reducedMotion) {
        endGesture(); lockSpring.jump(0); lockDrag = 0; lastFlickSpeed = 0; launchTile = null
    }
    // Tile whose app card is currently out (launched from it or returning to
    // it). That icon hides while the card covers it, as on iOS.
    property Item launchTile: null
    // Release speed (px/s) of the last committed home/back gesture; scales how
    // hard the landing icon is pushed along the card's direction of travel.
    property real lastFlickSpeed: 0
    // After a home/back release, while the card flies back into its dock icon:
    // the dock holds still so the card lands on a fixed target.
    readonly property bool dockReturning: gesture === "" && page === "home"
        && [settingsTile, notesTile, terminalTile, clockTile, aboutTile, calendarTile, weatherTile].some(t => t.launchedHere && t.appMotion.closeProgress > 0.004)
    property string lockWallpaper: "mist"
    property color lockClockColor: "#ffffff"
    readonly property color lockMinuteColor: lockClockColor
    readonly property color backgroundColor: "#f2f4f7"
    // Glass panels: translucent over the blurred backdrop.
    readonly property color panelColor: "#c8ffffff"
    readonly property color foreground: "#202e3c"
    readonly property color muted: "#526171"
    readonly property color blue: "#2563df"
    readonly property color nightInk: "#f2f0ff"
    // Status/navigation ink cross-fades between the night home and light pages.
    ColorMotion { id: chromeInkMotion; destination: ["home", "terminal", "quick", "clock", "weather"].indexOf(root.page) >= 0 ? root.nightInk : root.foreground }
    readonly property alias chromeInk: chromeInkMotion.value
    property real brightnessDemo: 0.65
    readonly property string typeface: uiFont.name || "Satoshi"
    FontLoader { id: uiFont; objectName: "uiFontLoader"; source: "assets/fonts/Satoshi-Variable.ttf" }
    FontLoader { id: lockFont; objectName: "lockFontLoader"; source: "assets/fonts/BarlowCondensed-ExtraLight.ttf" }
    property date now: new Date()
    readonly property string timeText: Qt.formatTime(now, "HH:mm")
    readonly property string hourText: Qt.formatTime(now, "HH")
    readonly property string minuteText: Qt.formatTime(now, "mm")
    readonly property string dateText: Qt.formatDate(now, "dddd, d MMMM")
    readonly property int bodySize: largeText ? 18 : 15
    property string note: "A place for your next idea.\n\nNotes stay in memory for this session only."
    readonly property bool locked: page === "lock"
    signal pageOpened(string name)

    function navigate(name) {
        if (name === page) return
        if (appPages.indexOf(page) >= 0) captureRecent(page)
        // Closing an app to home always shrinks it into its home-screen icon,
        // even if it was opened another way, and home zooms around that icon.
        if (name === "home" && appPages.indexOf(page) >= 0) prepareReturn(page)
        fromPage = page
        page = name
    }
    // Session-local task history. Removing a task never deletes app data or
    // kills background timers/processes; retained views preserve user context.
    property var recentApps: []
    property var recentShots: ({})
    property var recentShotHandles: ({})
    property var recentCaptureVersions: ({})
    property bool recentsOpen: false
    property string taskTransitionApp: ""
    property bool taskTransitionActive: false
    readonly property rect taskTransitionRect: Qt.rect(taskX.value, taskY.value, taskW.value, taskH.value)
    Spring { id: taskX; precision: 0.05 }
    Spring { id: taskY; precision: 0.05 }
    Spring { id: taskW; precision: 0.05 }
    Spring { id: taskH; precision: 0.05 }
    readonly property bool taskTransitionRunning: taskX.running || taskY.running || taskW.running || taskH.running
    property bool systemNavigationHeld: false
    onTaskTransitionRunningChanged: if (!taskTransitionRunning && taskTransitionActive && !systemNavigationHeld) taskTransitionActive = false
    function taskPose(rect) {
        taskX.jump(rect.x); taskY.jump(rect.y); taskW.jump(rect.width); taskH.jump(rect.height)
    }
    function taskMove(rect, velocity) {
        taskX.go(rect.x, velocity ? velocity.x : null, 0.38, 1); taskY.go(rect.y, velocity ? velocity.y : null, 0.38, 1)
        taskW.go(rect.width, null, 0.38, 1); taskH.go(rect.height, null, 0.38, 1)
        if (!taskTransitionRunning && !systemNavigationHeld) taskTransitionActive = false
    }
    function taskCardBounds(app) {
        const item = recentList.itemAtIndex(recentApps.indexOf(app))
        return item && item.previewItem ? renderedBounds(item.previewItem) : Qt.rect(width * 0.12, height * 0.13 + 38, width * 0.76, height * 0.76 - 38)
    }
    readonly property bool recentsActive: recentsOpen || recentsSpring.running || recentsSpring.value > 0.001
    readonly property real recentsProgress: Math.max(0, Math.min(1, recentsSpring.value))
    function captureRecent(app) {
        const versions = Object.assign({}, recentCaptureVersions)
        const version = (versions[app] || 0) + 1
        versions[app] = version; recentCaptureVersions = versions
        const content = findAppContent(app)
        if (content) content.grabToImage(function(result) {
            if (root.recentCaptureVersions[app] !== version || root.recentApps.indexOf(app) < 0) return
            const shots = Object.assign({}, root.recentShots)
            shots[app] = result.url
            const handles = Object.assign({}, root.recentShotHandles)
            handles[app] = result
            root.recentShotHandles = handles
            root.recentShots = shots
        }, Qt.size(width, height))
    }
    function findAppContent(app) {
        const m = motionFor(app)
        return m && m.host.contentSurface ? m.host.contentSurface : null
    }
    function openRecents(held) {
        if (locked || searchMode !== "" || appearance.visible) return
        systemNavigationHeld = held === true
        if (appPages.indexOf(page) >= 0) {
            captureRecent(page)
            const pose = renderedBounds(motionFor(page).host)
            taskTransitionApp = page
            taskPose(pose)
            taskTransitionActive = true
        }
        endGesture(); closeLauncher(); hideQuickActions()
        recentsOpen = true
        recentList.currentIndex = 0
        recentList.positionViewAtIndex(0, ListView.Center)
        recentsSpring.go(1, null, 0.38, 1)
        root.forceActiveFocus()
        Qt.callLater(function() {
            recentList.positionViewAtIndex(0, ListView.Center)
            if (taskTransitionActive && !systemNavigationHeld) taskMove(taskCardBounds(taskTransitionApp))
        })
    }
    function closeRecents() {
        systemNavigationHeld = false
        if (recentsOpen && appPages.indexOf(page) >= 0) {
            taskTransitionApp = page
            if (!taskTransitionActive) taskPose(taskCardBounds(page))
            taskTransitionActive = true
            taskMove(Qt.rect(0, 0, width, height))
        }
        recentsOpen = false; recentsSpring.go(0, null, 0.38, 1)
    }
    function resumeRecent(app) {
        systemNavigationHeld = false
        const continuing = taskTransitionActive && taskTransitionApp === app
        const pose = taskCardBounds(app)
        openPage(app)
        if (!continuing) { taskTransitionApp = app; taskPose(pose); taskTransitionActive = true }
        taskMove(Qt.rect(0, 0, width, height))
        recentsOpen = false; recentsSpring.go(0, null, 0.38, 1)
    }
    function removeRecent(app) {
        recentApps = recentApps.filter(a => a !== app)
        const versions = Object.assign({}, recentCaptureVersions)
        versions[app] = (versions[app] || 0) + 1; recentCaptureVersions = versions
        quitApp(app)
    }
    function quitApp(app) {
        const m = motionFor(app)
        if (!m || appPages.indexOf(app) < 0) return
        if (page === app) {
            // The dismissed thumbnail already flew away; do not resurrect an
            // icon-return animation for an app that has just been terminated.
            m.fromIcon = false
            page = "home"
        }
        if (taskTransitionApp === app) { taskTransitionActive = false; taskTransitionApp = "" }
        m.travelStop(); m.progress = 0
        m.host.contentLoaded = false
        const shots = Object.assign({}, recentShots); delete shots[app]; recentShots = shots
        const handles = Object.assign({}, recentShotHandles); delete handles[app]; recentShotHandles = handles
    }
    Spring { id: recentsSpring; precision: 0.001 }
    Spring { id: deckShift; precision: 0.05 }
    readonly property real recentsDeckShift: deckShift.value
    // Point (shell coordinates) that home zooms around: screen centre so the
    // whole Home page moves purely forward and backward in depth without
    // shifting laterally toward whichever icon was tapped.
    property point homeOrigin: Qt.point(width / 2, height / 2)
    function tileFor(name) { return { settings: settingsTile, about: aboutTile, notes: notesTile, clock: clockTile, terminal: terminalTile, calendar: calendarTile, weather: weatherTile }[name] }
    // Rest position of an app's home grid icon, independent of home's current zoom.
    // An icon is "on home" if it is in the dock or placed on the grid; its
    // effective `visible` is false whenever home is hidden under an app, so
    // that must not be used here (the card would fly to the screen centre).
    function onHome(name) {
        const t = tileFor(name)
        return !!t && (t.dock || t.slot !== undefined)
    }
    function iconPoint(name) {
        const t = tileFor(name)
        if (!onHome(name)) return Qt.point(width / 2, height / 2)
        const p = t.mapToItem(homePage, t.iconCenter.x, t.iconCenter.y)  // homePage is full screen
        return Qt.point(homePage.x + p.x, homePage.y + p.y)
    }
    // Centre of an item on home/Today in shell coordinates, independent of
    // home's current zoom (homePage is full screen).
    function homeCentre(item) {
        const p = item.mapToItem(homePage, item.width / 2, item.height / 2)
        return Qt.point(homePage.x + p.x, homePage.y + p.y)
    }
    // Apps opened from a widget close back into that widget (app -> Item);
    // opening from an icon, the launcher or a banner forgets it.
    property var widgetReturn: ({})
    function returnItem(name) {
        const w = widgetReturn[name]
        if (!w) return null
        // A Today widget is only reachable while the Today page is showing.
        if (String(w.objectName).indexOf("todayWidget_") === 0) return pagerSpring.value < 0.5 ? w : null
        // (Home may be hidden under the app, so check the widget is still on
        // home rather than its effective visibility.)
        return w.parent && w.width > 0 && homeWidgets.indexOf("w:" + w.kind) >= 0 ? w : null
    }
    // Aims a closing card: its widget if it came from one, else its icon.
    // Home only pages back from Today when the card is not going there.
    function aimReturn(m, name) {
        const w = returnItem(name)
        if (!w) pagerSpring.jump(1)
        // Return metadata may change, but never the visible card's pose.
        const t = tileFor(name)
        if (!w && !onHome(name)) addHomeItem(name, false)
        m.launchItem = w
        const face = w || t.contentItem.children[0]
        const r = face.mapToItem(homePage, 0, 0)
        const scale = w ? (w.scale || 1) : 1
        m.returnRect = Qt.rect(homePage.x + r.x, homePage.y + r.y, face.width * scale, face.height * scale)
        m.launchPoint = Qt.point(m.returnRect.x + m.returnRect.width / 2, m.returnRect.y + m.returnRect.height / 2)
        m.launchPagerShift = root.pagerShift
        launchTile = w || !onHome(name) ? null : tileFor(name)
        return m.launchPoint
    }
    // A full-screen app opened another way is re-aimed at its icon or widget; one still mid-launch keeps reversing into where it came from.
    function prepareReturn(name) {
        homeEditing = false; hideQuickActions()
        const m = motionFor(name)
        if (!m.fromIcon) m.fullGeometry()
        const widgetSource = m.session && (String(m.session.identity).indexOf("homeWidget_") === 0 || String(m.session.identity).indexOf("todayWidget_") === 0)
        if (!m.fromIcon || m.morph > 0.98 || (widgetSource && !returnItem(name)) || (m.session && m.session.returnTarget && returnItem(name) !== m.launchItem) || (!m.launchItem && !onHome(name))) {
            aimReturn(m, name)
            m.fromIcon = true
        } else if (!m.launchItem) pagerSpring.jump(1)
        homeOrigin = Qt.point(width / 2, height / 2)
    }
    // origin: optional point in shell coordinates that the new page zooms from.
    // source: the widget the app was opened from (it closes back into it).
    function openPage(name, origin, source) {
        if (locked && name !== "home") return
        if (["lock", "home", "quick", "settings", "about", "notes", "clock", "terminal", "calendar", "weather"].indexOf(name) < 0 || name === page) return
        if (name === "quick") previousPage = page
        homeOrigin = Qt.point(width / 2, height / 2)
        if (appPages.indexOf(name) >= 0) {
            motionFor(name).host.contentLoaded = true
            const m = motionFor(name)
            const continuing = m.fromIcon && m.active && (m.running || m.morph > 0.004)
            const r = Object.assign({}, widgetReturn)
            if (!continuing) {
                if (source) r[name] = source; else delete r[name]
                widgetReturn = r
                m.launchItem = source || null
                if (origin) m.capture(source || entryFace || (launchTile ? launchTile.contentItem.children[0] : null), origin)
                else m.fullGeometry()
            }
        }
        entryOrigin = origin || null
        navigate(name)
        entryOrigin = null
        pageOpened(name)
    }
    // Circle to search: invoked through startCircleSearch(), the screen freezes, circle or
    // scribble over anything, and an on-device search sheet springs up with
    // the selection. (No network: it searches apps and notes on this device.)
    property string searchMode: ""            // "", "draw", "result"
    property var searchStroke: []
    property rect searchRect: Qt.rect(0, 0, 0, 0)
    readonly property real searchGlow: searchIn.value
    function startCircleSearch() {
        if (locked || searchMode !== "") return
        endGesture()
        searchStroke = []
        searchQuery.text = ""
        searchMode = "draw"
        searchIn.go(1, null, 0.42, 0.82)
        root.grabToImage(r => { if (searchMode !== "") searchShot.source = r.url }, Qt.size(width, height))
    }
    function finishStroke() {
        const pts = searchStroke
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        for (const p of pts) { x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y) }
        if (pts.length < 3 || Math.max(x1 - x0, y1 - y0) < 24) { endCircleSearch(); return }
        const pad = 10
        x0 = Math.max(0, x0 - pad); y0 = Math.max(0, y0 - pad)
        x1 = Math.min(width, x1 + pad); y1 = Math.min(height, y1 + pad)
        searchRect = Qt.rect(x0, y0, Math.max(60, x1 - x0), Math.max(60, y1 - y0))
        searchMode = "result"
        selectPop.jump(0); selectPop.go(1, 2.5, 0.4, 0.62)
        sheetSpring.go(1, null, 0.46, 0.8)
    }
    function endCircleSearch() {
        if (searchMode === "") return
        searchMode = "closing"
        searchIn.go(0, null, 0.3, 1); sheetSpring.go(0, null, 0.3, 1); selectPop.go(0, null, 0.24, 1)
        if (!searchIn.running) { searchMode = ""; searchShot.source = "" }
        root.forceActiveFocus()
    }
    function searchResults(q) {
        q = q.trim().toLowerCase()
        const out = []
        for (const name of appPages)
            if (q === "" || name.indexOf(q) >= 0) out.push({ app: name, title: name.charAt(0).toUpperCase() + name.slice(1), detail: "App" })
        if (q !== "" && note.toLowerCase().indexOf(q) >= 0) {
            const i = note.toLowerCase().indexOf(q)
            out.push({ app: "notes", title: "In Notes", detail: "…" + note.substr(Math.max(0, i - 16), 48).replace(/\n/g, " ") + "…" })
        }
        return out
    }
    // Control center cascade (HyperOS-like): one spring drives the panel; each
    // row reads it with a small lag, so rows drop in top to bottom and land
    // with a shared overshoot. During pull/dismiss the finger drives it.
    Spring { id: ccSpring; precision: 0.001 }
    readonly property real ccReveal: ccSpring.value
    function ccRow(r) { const d = r * 0.07; return (ccReveal - d) / (1 - d) }
    function ccSettle(velocity) {
        if (gesture === "pull" || gesture === "dismiss") return
        const v = velocity !== undefined ? velocity : null
        const fast = v !== null ? highVelocityFactor(v * 260) : 0
        // Critically damped for slow/tap opens; only fast swipes overshoot slightly.
        if (page === "quick") ccSpring.go(1, v, 0.44, 1 - 0.16 * fast)
        else ccSpring.go(0, v, 0.3, 1)
    }
    onGestureRevealChanged: {
        if (gesture === "pull") ccSpring.jump(gestureReveal)
        else if (gesture === "dismiss") ccSpring.jump(1 - gestureReveal)
    }
    onGestureChanged: ccSettle()
    function goHome(releaseSpeed) {
        if (locked) return
        if (recentsActive) {
            systemNavigationHeld = false
            if (appPages.indexOf(page) >= 0) {
                const pose = taskTransitionActive && taskTransitionApp === page ? taskTransitionRect : taskCardBounds(page)
                const velocity = taskTransitionActive && taskTransitionApp === page
                    ? { x: taskX.velocity, y: taskY.velocity, width: taskW.velocity, height: taskH.velocity } : null
                const m = motionFor(page)
                aimReturn(m, page)
                m.adoptTaskPose(pose, velocity)
            }
            taskTransitionActive = false
            recentsOpen = false; recentsSpring.go(0, null, 0.38, 1)
        } else closeRecents()
        lastFlickSpeed = Math.max(0, releaseSpeed || 0); endGesture(); closeLauncher(); navigate("home")
    }
    function goBack() {
        if (locked) return
        if (recentsActive) { closeRecents(); return }
        endGesture()
        navigate(page === "quick" ? previousPage : "home")
    }
    function demoLock() { endGesture(); lockDrag = 0; coverReturn = ""; navigate("lock") }

    // Motion vocabulary: physics springs, not fixed curves. Each is described like
    // a SwiftUI/iOS spring: response (seconds for one undamped oscillation) and
    // damping fraction (1 = no overshoot, lower = bouncier). Springs keep their
    // velocity when retargeted, and gestures hand them the finger's release speed.
    // Spring presets. Same model as iOS: response (s) and damping fraction;
    // fromBounce(duration, bounce) is the WWDC23 parametrisation.
    function fromBounce(duration, bounce) { return { response: duration, damping: 1 - Math.max(0, Math.min(0.9, bounce)) } }
    // WWDC18: quiet, critically damped motion by default. Bounce/overshoot
    // only engages when release velocity is high (fast flicks).
    // ColorOS 15/16-inspired unified spring curve ("silky / 德芙" deceleration):
    //   - Smooth, unhurried, critically damped opening (response 0.36s, damping 1)
    //     where position and size expand together cleanly without snapping.
    //   - Unified closing spring (response 0.40s) with soft deceleration and
    //     matching position/size timing so the card glides directly into its
    //     icon instead of shrinking prematurely into a tiny floating square.
    //   - Slight elastic rebound only on high-velocity flicks (soft bounce).
    readonly property var springSmooth: ({ response: 0.42, damping: 1 })
    readonly property var springSnappy: ({ response: 0.36, damping: 1 })
    readonly property var springBouncy: ({ response: 0.52, damping: 0.76 })
    readonly property var springLaunch: ({ response: 0.36, damping: 1 })
    readonly property var springClose: ({ response: 0.40, damping: 1 })
    // Maps release speed (px/s) into 0..1 overshoot intensity: 0 for normal/slow
    // taps and drags (< 700 px/s), ramping gently for fast flicks.
    function highVelocityFactor(speed) {
        const s = Math.abs(speed || 0)
        return Math.max(0, Math.min(1, (s - 700) / 1400))
    }
    function animationDelta(seconds) { return Number.isFinite(seconds) ? Math.max(0, seconds) : 0 }
    readonly property real coveredZoom: 0.94
    readonly property real unlockZoom: 1.15
    // ColorOS Home depth: Home sinks smoothly backward (0.93) when an app opens
    // and floats smoothly back up to 1.0 when closing.
    readonly property real diveZoom: 0.93
    signal staggerRequested(string name, real from)
    signal arrivalPrepare(string name)

    // Returns spring targets for one page controller given the current navigation.
    // morph (apps only): 0 = the card is its 56 px home icon, 1 = full screen.
    // fade: response of the opacity spring (always critically damped).
    function motionSpec(motion) {
        const name = motion.name
        function spec(base, extra) {
            return Object.assign({ offset: 0, zoom: 1, shiftX: 0, morph: 1, fromOffset: 0, fromZoom: 1, fromMorph: 1, fade: 0.32 }, base, extra)
        }
        if (motion.covered) return spec(springSnappy, { zoom: coveredZoom })
        if (name === "quick") {
            const fast = gestureCommit === "pull" ? highVelocityFactor(lastFlickSpeed) : 0
            return motion.shown ? spec(fast > 0 ? { response: 0.44, damping: 1 - 0.16 * fast } : springSmooth, { fade: 0.22 })
                                : spec(springSnappy, { offset: gestureCommit ? motion.offset - 60 : -32, fade: 0.26 })
        }
        if (name === "lock") {
            if (gestureCommit === "notify") {
                const fast = highVelocityFactor(lastFlickSpeed)
                return spec(fast > 0 ? { response: 0.44, damping: 1 - 0.16 * fast } : springSmooth)
            }
            return motion.shown ? spec(springSmooth, { fromOffset: -64 })
                                : spec({ response: 0.42, damping: 1 }, { offset: -height, fade: 0.5 })
        }
        if (name === "home") {
            if (motion.shown) {
                if (fromPage === "lock") return spec({ response: 0.5, damping: 1 }, { fromZoom: unlockZoom, stagger: true, fade: 0.4 })
                // The exiting app owns its elastic settle. Home returns quietly
                // without inheriting the flick's bounce.
                return spec(springSmooth,
                            { fromZoom: fromPage === "quick" ? coveredZoom : diveZoom,
                              stagger: false, fade: 0.36 })
            }
            return spec(springSmooth, { zoom: page === "lock" ? 1.04 : diveZoom, fade: page === "lock" ? 0.3 : 0.42 })
        }
        // Apps
        if (motion.shown)
            return entryOrigin ? spec(springLaunch, { fromMorph: 0, origin: entryOrigin, fade: 0.2 })
                               : spec(springSmooth, { fromZoom: 0.9 })
        // To home: the card flies back into its icon (zoom/offset from a gesture
        // relax in parallel, so the card lands exactly on the icon).
        if (page === "home" && motion.fromIcon) return spec(springClose, { morph: 0 })
        return spec(springSnappy, { zoom: appPages.indexOf(page) >= 0 ? coveredZoom : 0.9, fade: 0.26 })
    }

    // Gesture navigation. One gesture at a time drives two pages directly:
    //   home    – swipe up from the bottom edge in an app: it shrinks into a card
    //   back    – swipe inward from the left or right edge in an app: it
    //             follows the finger as a shrinking card, then flies into its icon
    //   pull    – swipe down from the top edge: the control center follows
    //   dismiss – swipe up on the control center: it lifts away
    // gestureDistance is in shell pixels along the gesture direction. Release
    // either commits (motion continues from the finger) or springs back.
    property string gesture: ""
    property real gestureDistance: 0
    // Sideways finger travel (home gesture only): the card follows it 1:1.
    property real gestureDx: 0
    // Back gesture: +1 from the left edge (finger moves right), -1 from the right
    // edge; the finger's height places the back indicator.
    property int gestureSide: 1
    property real gestureY: height / 2
    readonly property real backCommitDistance: width * 0.35
    property string gestureCommit: ""
    readonly property var appPages: ["settings", "about", "notes", "clock", "terminal", "calendar", "weather"]
    readonly property string gestureTarget: gesture === "pull" ? "quick" : gesture === "notify" ? "lock" : gesture === "dismiss" ? previousPage
                                          : gesture !== "" ? "home" : ""
    readonly property real gestureSpan: gesture === "back" ? width : gesture === "home" ? 340 : gesture === "notify" ? height : 260
    readonly property real gestureReveal: gesture === "" ? 0 : Math.max(0, Math.min(1, gestureDistance / gestureSpan))
    // Rubber-band past full travel when pulling down the notification sheet or control center.
    readonly property real gestureOverpull: gesture === "" ? 0 : Math.max(0, gestureDistance - gestureSpan) * 0.22
    // Home card: shrinks smoothly with travel, keeping its centre near the
    // middle of the screen instead of launching upward toward the top edge
    // while you drag.
    // A landscape widget can be almost screen-wide. Its dragged card must not
    // become narrower than its return slot before the release spring starts.
    readonly property real homeShrink: {
        const m = motionFor(page)
        return m && m.launchItem ? Math.min(0.62, Math.max(0, 1 - m.launchSize.width / width)) : 0.62
    }
    readonly property real homeShrinkSpan: 280
    function homeCardZoom(d) { return 1 - homeShrink * (1 - Math.exp(-Math.max(0, d) / homeShrinkSpan)) }
    // Back card: follows the finger sideways 1:1 and shrinks a little (never
    // below 85%), so it reads as a card that can fly into its icon.
    readonly property real backShrink: 0.15
    readonly property real backShrinkSpan: 180
    function backCardZoom(d) { return 1 - backShrink * (1 - Math.exp(-Math.max(0, d) / backShrinkSpan)) }
    readonly property real gestureSourceZoom: gesture === "home" ? homeCardZoom(gestureDistance)
                                            : gesture === "back" ? backCardZoom(gestureDistance)
                                            : gesture === "pull" ? 1 - (1 - coveredZoom) * gestureReveal : 1
    readonly property real gestureSourceX: gesture === "back" ? gestureSide * gestureDistance : gesture === "home" ? gestureDx : 0
    readonly property real gestureSourceY: gesture === "home" ? height / 2 * (1 - gestureSourceZoom) - gestureDistance
                                         : gesture === "dismiss" ? -gestureDistance * 0.5 : 0
    // The page under a pulling control center clears quickly so the two never muddle.
    readonly property real gestureSourceFade: gesture === "pull" ? Math.max(0, 1 - gestureReveal * 2.2)
                                            : gesture === "dismiss" ? 1 - gestureReveal : 1
    readonly property real gestureTargetZoom: gesture === "home" || gesture === "back" ? diveZoom - (diveZoom - 1) * gestureReveal
                                            : gesture === "dismiss" ? coveredZoom + (1 - coveredZoom) * gestureReveal : 1
    readonly property real gestureTargetY: gesture === "pull" ? -40 * (1 - gestureReveal) + gestureOverpull
                                         : gesture === "notify" ? -height * (1 - gestureReveal) + gestureOverpull : 0
    // Items on a page being revealed by a finger converge with it (unlock only;
    // app close moves the whole Home page purely forward/backward in depth).
    readonly property string trackingPage: locked && lockDrag < 0 ? "home" : (gesture === "back" || gesture === "home") ? "" : gestureTarget
    readonly property real trackingPeek: locked ? unlockPeek : gestureReveal
    function motionFor(name) {
        return { lock: lockMotion, home: homeMotion, quick: quickMotion, settings: settingsSurface.motion,
                 about: aboutSurface.motion, notes: notesSurface.motion, clock: clockSurface.motion,
                 terminal: terminalSurface.motion, calendar: calendarSurface.motion,
                 weather: weatherSurface.motion }[name] || null
    }
    function gestureAllowed(kind) {
        if (locked || appearance.visible || recentsActive) return false
        if (kind === "home" || kind === "back") return appPages.indexOf(page) >= 0
        if (kind === "pull" || kind === "notify") return page !== "quick" && launcherMode === ""
        if (kind === "dismiss") return page === "quick"
        return false
    }
    function beginGesture(kind) {
        if (!gestureAllowed(kind)) return false
        gestureSpring.stop()
        // Home is about to be revealed: aim return metadata while keeping
        // Home's zoom origin centered so the page only moves forward/backward.
        if (kind === "home" || kind === "back") { aimReturn(motionFor(page), page); homeOrigin = Qt.point(width / 2, height / 2) }
        if (gesture !== "" && gesture !== kind) endGesture()
        // Pulling the notification sheet starts from directly above the top
        // edge, not stacked onto the -height offset left by a previous unlock.
        if (kind === "notify") { lockMotion.travelStop(); lockMotion.offset = 0 }
        gesture = kind
        if (trackingPage !== "") arrivalPrepare(trackingPage)
        return true
    }
    function endGesture() { gestureSpring.stop(); gesture = ""; gestureDistance = 0; gestureDx = 0; cancelFrom = 0 }
    // Hands the finger-driven pose to the page controllers, then navigates; the
    // controllers animate onward from exactly where the finger left things.
    // velocity: finger speed along the gesture at release (px/s, + = forward),
    // converted into each spring's units so the motion carries the flick.
    // velocityX: sideways finger speed (home gesture), px/s.
    function commitGesture(velocity, velocityX) {
        const kind = gesture, target = gestureTarget
        if (kind === "") return
        const v = Math.max(0, Math.min(4000, velocity || 0))
        const vx = Math.max(-3000, Math.min(3000, velocityX || 0))
        const d = gestureDistance
        const gestureSideAtRelease = gestureSide
        lastFlickSpeed = Math.hypot(v, vx)
        const src = motionFor(page), dst = motionFor(target)
        const geometryVelocity = src.geometryVelocity()
        const pose = {
            radius: src.cardRadius * src.shownZoom,
            srcZoom: src.shownZoom, srcX: src.shownX, srcY: gestureSourceY, srcVis: src.visibility,
            dstZoom: dst.shownZoom, dstY: gestureTargetY, dstVis: dst.visibility
        }
        src.travelStop(); dst.travelStop()
        endGesture()
        src.zoom = pose.srcZoom; src.shiftX = pose.srcX; src.offset += pose.srcY; src.progress = pose.srcVis
        dst.zoom = pose.dstZoom; dst.offset += pose.dstY; dst.progress = pose.dstVis
        if (kind === "home") {
            src.fromIcon = true
            // The card keeps the finger's momentum: its exact velocity in every
            // axis seeds the springs, so a flick throws it and it curves into
            // the icon rather than starting a canned animation.
            const zoomRate = -homeShrink / homeShrinkSpan * Math.exp(-d / homeShrinkSpan) * v
            src.kick = { offset: -height / 2 * zoomRate - v, zoom: zoomRate, shiftX: vx, morph: -v / 2400, geometry: geometryVelocity, radius: pose.radius }
            dst.kick = { zoom: 0 }
        } else if (kind === "back") {
            // Same icon close as home, from the sideways card pose: the flick's
            // sideways speed and shrink rate seed the springs, so the card keeps
            // moving with the finger, curves back and lands on its icon.
            src.fromIcon = true
            const zoomRate = -backShrink / backShrinkSpan * Math.exp(-d / backShrinkSpan) * v
            src.kick = { shiftX: gestureSideAtRelease * v, zoom: zoomRate, morph: -v / 2400, geometry: geometryVelocity, radius: pose.radius }
            dst.kick = { zoom: 0 }
        } else if (kind === "notify") {
            dst.kick = { offset: v }
        } else if (kind === "pull") {
            dst.kick = { offset: 40 * v / 260 }
        } else if (kind === "dismiss") {
            src.kick = { offset: -0.5 * v }
        }
        gestureCommit = kind
        if (kind === "notify") { coverReturn = page; notesExpanded = false; navigate("lock") }
        else if (kind === "dismiss") { navigate(target); ccSettle(-v / 260) }
        else { openPage(target); if (kind === "pull") ccSettle(v / 260) }
        gestureCommit = ""
    }
    // Sideways offset is carried back in proportion to the distance spring.
    property real cancelFrom: 0
    property real cancelDx: 0
    function cancelGesture(velocity) {
        if (gesture === "") return
        if (reducedMotion || Math.abs(gestureDistance) < 0.5) { endGesture(); return }
        cancelFrom = gestureDistance; cancelDx = gestureDx
        gestureSpring.jump(gestureDistance)
        const v = Math.max(-4000, Math.min(4000, velocity || 0))
        const fast = highVelocityFactor(v)
        gestureSpring.go(0, v, 0.34, 1 - 0.16 * fast)
    }
    // Elastic return to rest after an uncommitted gesture.
    Spring {
        id: gestureSpring
        precision: 0.2
        onValueChanged: if (running) {
            root.gestureDistance = value
            if (root.cancelFrom > 0) root.gestureDx = root.cancelDx * Math.max(0, value) / root.cancelFrom
        }
        onRested: root.endGesture()
    }
    // Release speed (units/s) from the last ~100 ms of {t, d} samples. A finger
    // that pauses before lifting does not fling.
    function releaseVelocity(samples, key) {
        const t = Date.now(), k = key || "d"
        const recent = samples.filter(p => t - p.t <= 100)
        if (recent.length < 2) return 0
        const a = recent[0], b = recent[recent.length - 1]
        return b.t > a.t ? (b[k] - a[k]) * 1000 / (b.t - a.t) : 0
    }

    // Interactive unlock: the lock sheet follows the pointer, home peeks beneath.
    property real lockDrag: 0
    readonly property real unlockPeek: locked && coverReturn === "" ? Math.min(1, -lockDrag / 320) : 0
    readonly property real homeOpacity: Math.max(homeMotion.visibility, unlockPeek)
    readonly property real sessionDepth: Math.max(0, ...appPages.map(name => {
        const m = motionFor(name)
        return m && m.fromIcon && m.active ? Math.max(0, Math.min(1, m.closeProgress)) : 0
    }))
    readonly property real homeZoom: recentsActive ? 1 + (diveZoom - 1) * Math.max(recentsProgress * 0.5, page === "home" ? sessionDepth : 0)
                                    : unlockPeek > homeMotion.progress ? unlockZoom - (unlockZoom - 1) * unlockPeek
                                    : gesture === "" && page === "home" ? homeMotion.zoom
                                    : sessionDepth > 0 && gesture === "" ? 1 + (diveZoom - 1) * sessionDepth : homeMotion.zoom
    // Depth magnitude in 0..|1 - diveZoom| whether Home zooms in (unlock) or
    // recedes behind an opening app (diveZoom < 1).
    readonly property real homeDepth: Math.abs(homeMotion.shownZoom - 1)
    readonly property real appWallpaperBlur: {
        if (locked || (page === "home" && fromPage === "lock" && homeMotion.running)) return 0
        const d = Math.max(0, (1 - homeMotion.shownZoom) / Math.max(0.01, 1 - diveZoom))
        return Math.max(0, Math.min(1, d))
    }
    // Quadratic falloff: the lock stays a near-solid sheet for small drags (home is
    // revealed beneath it rather than through it), then fades as it travels away.
    readonly property real lockTravel: Math.min(1, Math.abs(Math.min(0, lockMotion.offset + lockDrag)) / (height * 0.7))
    // The cover sheet slides as a solid sheet; only the unlock fades it.
    readonly property real lockOpacity: lockMotion.visibility * (coverReturn !== "" || gesture === "notify" ? 1 : 1 - lockTravel * lockTravel)
    // velocity: lock sheet speed at release (px/s, negative = upward).
    function commitUnlock(velocity) {
        if (coverReturn !== "") {
            lockMotion.offset += lockDrag
            lockMotion.kick = { offset: Math.max(-5000, Math.min(0, velocity || 0)) }
            lockDrag = 0
            const back = coverReturn
            navigate(back)
            return
        }
        const peek = unlockPeek
        const v = Math.max(-5000, Math.min(0, velocity || 0))
        homeMotion.travelStop()
        homeMotion.progress = peek
        homeMotion.zoom = unlockZoom - (unlockZoom - 1) * peek
        homeMotion.kick = { zoom: (unlockZoom - 1) * v / 320 }
        lockMotion.offset += lockDrag
        lockMotion.kick = { offset: v }
        lockDrag = 0
        openPage("home")
    }
    function cancelUnlock(velocity) {
        if (reducedMotion) { lockDrag = 0; return }
        lockSpring.jump(lockDrag)
        lockSpring.go(0, Math.max(-4000, Math.min(4000, velocity || 0)), 0.36, 0.7)
    }
    Spring {
        id: lockSpring
        precision: 0.2
        onValueChanged: if (running) root.lockDrag = value
        onRested: root.lockDrag = 0
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }
    // A running terminal keeps Escape, Ctrl+L and Ctrl+K for the shell inside it.
    readonly property bool terminalKeys: page === "terminal" && terminalLoader.status === Loader.Ready
    Shortcut { sequence: "Escape"; enabled: !appearance.visible && !root.terminalKeys && root.searchMode === "" && root.launcherMode === "" && !root.homeEditing && root.qaApp === "" && root.qaWidget === ""; onActivated: root.goBack() }
    Shortcut { sequence: "Escape"; enabled: root.homeEditing || root.qaApp !== "" || root.qaWidget !== ""; onActivated: { root.hideQuickActions(); root.homeEditing = false } }
    Shortcut { sequence: "Escape"; enabled: root.launcherMode !== ""; onActivated: root.closeLauncher() }
    Shortcut { sequence: "Escape"; enabled: root.searchMode !== ""; onActivated: root.endCircleSearch() }
    Shortcut { sequence: "Alt+Home"; enabled: !appearance.visible; onActivated: root.goHome() }
    Shortcut { sequence: "Ctrl+L"; enabled: !root.terminalKeys; onActivated: root.demoLock() }
    Shortcut { sequence: "Ctrl+K"; enabled: !appearance.visible && !root.terminalKeys; onActivated: root.openPage("quick") }

    // Home wallpaper: the user's own image when configured (never bundled), else
    // "Verträumtes anime girl" by Sandra Höfer, CC BY-SA 3.0 (see
    // assets/wallpapers/README.md). Any aspect is cropped to the screen around a
    // horizontal focus point and graded for legible white type. It stays fixed,
    // dimming and blurring in step with app opening and closing.
    // Home wallpaper: zooms noticeably in/out with app open/close (plus
    // Search/App Library and Control Center reveals) while staying >= 1.0 so
    // clip: true never exposes black edges.
    readonly property real wallpaperAppZoom: 1 + Math.max(appWallpaperBlur, Math.min(1, quickBlur) * 0.6) * 0.24
    Item {
        id: homeWallpaper
        objectName: "homeWallpaper"
        anchors.fill: parent
        clip: true
        // Always opaque: it is the backdrop of every transition, so pages
        // cross-fading or a card growing never reveal the black window.
        opacity: 1
        layer.enabled: root.blurWarm || root.appWallpaperBlur > 0
        layer.effect: BackdropBlur {
            objectName: "wallpaperTransitionBlur"
            blur: Math.max(root.quickBlur, root.appWallpaperBlur)
        }
        visible: opacity > 0
        readonly property real depth: root.appWallpaperBlur
        Image {
            id: wallpaperImage
            objectName: "wallpaperImage"
            readonly property real aspect: implicitHeight > 0 ? implicitWidth / implicitHeight : 0.75
            readonly property real focusX: root.customWallpaper ? root.wallpaperFocus : 0.48
            height: parent.height
            width: Math.max(parent.width, height * aspect)
            x: Math.max(parent.width - width, Math.min(0, parent.width / 2 - width * focusX))
            scale: root.wallpaperAppZoom
            transformOrigin: Item.Center
            source: root.customWallpaper ? root.wallpaperSource : "assets/wallpapers/think-different.jpg"
            // Large photos decode at screen resolution, off the UI thread.
            sourceSize.height: 2280
            asynchronous: true
            onStatusChanged: if (status === Image.Error && root.customWallpaper) root.wallpaperBroken = true
            fillMode: Image.PreserveAspectCrop
            smooth: true; mipmap: true
        }
        // Night grade: pull the pale cloak down so white labels stay readable.
        Rectangle { anchors.fill: parent; color: "#0a1240"; opacity: 0.12 }
        // Depth dim: darkens in step with the recede zoom behind a launching app.
        Rectangle {
            objectName: "wallpaperDim"
            anchors.fill: parent; color: "#000000"
            opacity: 0.45 * Math.max(0, Math.min(1, homeWallpaper.depth))
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#66050a24" }
                GradientStop { position: 0.22; color: "#00050a24" }
                GradientStop { position: 0.55; color: "#00050a24" }
                GradientStop { position: 1.0; color: "#b3050a24" }
            }
        }
    }
    Rectangle {
        objectName: "quickScrim"
        z: 2
        anchors.fill: parent
        visible: quickMotion.visibility > 0
        opacity: quickMotion.visibility
        color: "#8c18191d"
    }

    // Damped harmonic oscillator, stepped every frame (semi-implicit Euler at
    // 240 Hz substeps). Retargeting keeps the current velocity, so interrupted
    // motion never stops dead or jumps: the iOS/UIKit spring model.
    component Spring: MotionValue { reducedMotion: root.reducedMotion }

    // Page controllers spring render properties, never Layout-owned geometry.
    // Every property moves at once (in parallel) on its own spring and retargets
    // from its current value and velocity on interruption. Only a fully faded
    // page is hidden. A page under the control center stays shown ("covered").
    component PageMotion: Item {
        id: motion
        required property string name
        required property Item host
        readonly property bool selected: root.page === name
        readonly property bool covered: name !== "quick" && name !== "lock" && (root.page === "quick" && root.previousPage === name
                                                                             || root.page === "lock" && root.coverReturn === name)
        readonly property bool shown: selected || covered
        property alias progress: progressSpring.value
        property alias offset: offsetSpring.value
        property alias zoom: zoomSpring.value
        property alias shiftX: shiftSpring.value
        property alias morph: morphSpring.value
        // Card centre travels on its own (slightly stiffer) spring, so position
        // and size are decoupled and the card arcs like an iOS app launch.
        property alias morphPos: morphPosSpring.value
        readonly property real morphVelocity: morphSpring.velocity
        readonly property real morphPositionVelocity: morphPosSpring.velocity
        readonly property real morphTarget: morphSpring.target
        // How far a closing card still is from its icon: it has landed only
        // once both its size *and* its position have arrived.
        readonly property real closeProgress: morphSpring.target === 0 ? Math.max(morph, morphPos) : morph
        property bool fromIcon: false
        property point launchPoint: Qt.point(0, 0)
        // The widget this card grows from / closes into (null: an app icon).
        property Item launchItem: null
        property var session: null
        property rect returnRect: Qt.rect(0, 0, root.appIconSize, root.appIconSize)
        readonly property size launchSize: Qt.size(returnRect.width, returnRect.height)
        // Horizontal pager tracking: if the user swipes between Home and Today
        // View while an app card is flying back into a Home/Today icon or
        // widget, track the page's live horizontal delta so the flying app
        // moves seamlessly with the page without referencing `active`/`landed`
        // (which would create a QML binding loop).
        property real launchPagerShift: 0
        readonly property real livePagerDelta: (fromIcon && morphSpring.target === 0 && !selected && !gestureSource)
            ? (root.pagerShift - launchPagerShift) : 0
        readonly property point liveLaunchPoint: Qt.point(launchPoint.x + livePagerDelta, launchPoint.y)
        function capture(face, origin) {
            const r = face ? root.renderedBounds(face) : Qt.rect(origin.x - root.appIconSize / 2, origin.y - root.appIconSize / 2, root.appIconSize, root.appIconSize)
            session = { identity: face ? face.objectName : name, rect: r, radius: launchItem ? 22 * r.width / face.width : root.iconCornerRadius * r.width / root.appIconSize, face: face, returnTarget: launchItem, externalIcon: root.entryFace !== null }
            returnRect = r; launchPoint = Qt.point(r.x + r.width / 2, r.y + r.height / 2)
            launchPagerShift = root.pagerShift
            centerXSpring.jump(launchPoint.x); centerYSpring.jump(launchPoint.y)
            widthSpring.jump(r.width); heightSpring.jump(r.height)
            radiusSpring.jump(session.radius)
        }
        function fullGeometry() { centerXSpring.jump(root.width / 2); centerYSpring.jump(root.height / 2); widthSpring.jump(root.width); heightSpring.jump(root.height); radiusSpring.jump(0) }
        function adoptTaskPose(rect, velocity) {
            travelStop()
            fromIcon = true; roundingOpening = false; closeBaked = true
            zoomSpring.jump(1); offsetSpring.jump(0); shiftSpring.jump(0)
            centerXSpring.jump(rect.x + rect.width / 2); centerYSpring.jump(rect.y + rect.height / 2)
            widthSpring.jump(rect.width); heightSpring.jump(rect.height)
            morphSpring.jump(0.5); morphPosSpring.jump(0.5)
            radiusSpring.jump(28 * Math.max(0, Math.min(1, (root.width - rect.width) / (root.width * 0.24))))
            kick = velocity ? { centerX: velocity.x + velocity.width / 2, centerY: velocity.y + velocity.height / 2,
                                width: velocity.width, height: velocity.height } : {}
        }
        function geometryVelocity() { return { x: centerXSpring.velocity, y: centerYSpring.velocity, width: widthSpring.velocity, height: heightSpring.velocity } }
        // Gesture transforms are folded into shell-space channels on release.
        // X/Y retain independent momentum; reversal never changes their basis.
        property bool closeBaked: false
        property rect closeFrom: Qt.rect(0, 0, root.width, root.height)
        property real closeRadius: 0
        property bool roundingOpening: false
        property real cornerBlendStart: 1
        readonly property real cornerProgress: Math.max(0, Math.min(1,
            (cardRect.width - launchSize.width) / Math.max(1, root.width - launchSize.width)))
        // One-shot initial velocities for the next move(), e.g. from a gesture.
        property var kick: ({})
        property real effectiveZoom: zoom
        property real extraY: 0
        property point zoomOrigin: Qt.point(root.width / 2, root.height / 2)
        // A live gesture overrides the pose of the page it drags (source) and
        // the page it reveals (target).
        readonly property bool gestureSource: root.gesture !== "" && selected
        readonly property bool gestureTarget: root.gesture !== "" && root.gestureTarget === name
        // Closing into an icon: whatever pose the card still carries (the
        // gesture's lift, sideways shift and shrink) is folded away over the
        // last stretch of the morph, so the card always arrives *exactly* on
        // its icon instead of reaching icon size beside it and jumping.
        readonly property real poseBlend: {
            if (!fromIcon || gestureSource || morphSpring.target !== 0) return 1
            const t = Math.max(0, Math.min(1, closeProgress / 0.35))
            return t * t * (3 - 2 * t)
        }
        readonly property real shownZoom: gestureSource ? root.gestureSourceZoom : gestureTarget ? root.gestureTargetZoom
                                                         : 1 + (effectiveZoom - 1) * poseBlend
        readonly property real shownX: gestureSource ? root.gestureSourceX : shiftX * poseBlend
        readonly property real shownY: offset * poseBlend + extraY + (gestureSource ? root.gestureSourceY : gestureTarget ? root.gestureTargetY : 0)
        readonly property real visibility: gestureSource ? progress * root.gestureSourceFade
                                         : gestureTarget ? (root.gesture === "notify" ? 1 : Math.max(progress, root.gestureReveal)) : progress
        readonly property bool morphing: morphSpring.running || morphPosSpring.running || centerXSpring.running || centerYSpring.running || widthSpring.running || heightSpring.running || (fromIcon && morph < 0.999)
        readonly property bool active: shown || progress > 0 || gestureTarget || running || (fromIcon && morphTarget === 0 && !landed)
        // App cards: geometry interpolates from the launch icon to full screen.
        readonly property rect cardRect: {
            // Inward travel leads growth, so a source initially inside the
            // display stays inside naturally. When closing size dips below the
            // icon's target size (zooming back before popping up), keep the
            // dip uniform/square instead of squashing height faster than width.
            // During a Home/Today page swipe, add livePagerDelta so the flying
            // card rides seamlessly with its page and lands on the moved icon.
            if (!fromIcon) return Qt.rect(0, 0, root.width, root.height)
            const w = Math.max(12, widthSpring.value)
            const minH = launchSize.width > 0 ? w * (launchSize.height / launchSize.width) : w
            const h = morphSpring.target === 0 && w < launchSize.width ? minH : Math.max(12, heightSpring.value)
            return Qt.rect(centerXSpring.value + livePagerDelta - w / 2, centerYSpring.value - h / 2, w, h)
        }
        // Where the card's centre actually is on screen (after zoom and shift).
        readonly property point screenCentre: {
            const r = cardRect, z = shownZoom, o = zoomOrigin
            return Qt.point(o.x + (r.x + r.width / 2 - o.x) * z + shownX,
                            o.y + (r.y + r.height / 2 - o.y) * z + shownY)
        }
        // Keep rounded, zooming corners until the final 10% of opening.
        // Fully open apps are rectangular; floating gesture cards stay rounded.
        readonly property real cardRadius: {
            const gestureRound = Math.max(0, Math.min(1, (1 - shownZoom) / 0.15))
            const blend = roundingOpening ? Math.min(1, root.openingCornerRadius(cornerProgress, 1) / cornerBlendStart) : 1
            // When closing via tap/goHome from full screen (radiusSpring started
            // at 0), ramp corner radius immediately with size instead of slowly
            // lagging behind as a sharp rectangle.
            const closeTargetR = launchItem ? 22 : root.iconCornerRadius
            const closeFloorR = morphSpring.target === 0 && fromIcon && !closeBaked
                ? closeTargetR * Math.min(1, (1 - cornerProgress) / 0.18) : 0
            const r = Math.max(radiusSpring.value * blend, closeFloorR)
                      + (gestureSource ? root.displayRadius * gestureRound / Math.max(0.3, shownZoom) : 0)
            return Math.max(0, Math.min(r, cardRect.width / 2, cardRect.height / 2))
        }
        // An icon-launched card is opaque while it morphs (its icon face covers
        // it at small sizes) and only fades in its last few pixels into the icon.
        // Closing, it stays solid the whole way (at icon size it *looks* like
        // the icon) and is swapped for the real icon only once it has
        // physically arrived, in the same frame, so the icon really travels.
        // Landed: nearly icon-sized and within a few px of the icon. The icon
        // then takes over the card's exact residual offset, size and velocity
        // (see AppTile), so there is no slow creep over the last pixels.
        // A widget has no landing squish to hide the hand-off, so it waits
        // until the card is (nearly) pixel-exact on it.
        readonly property bool landed: morphSpring.target === 0 && fromIcon && !running
                                       && Math.hypot(screenCentre.x - liveLaunchPoint.x, screenCentre.y - liveLaunchPoint.y) < 0.5
                                       && Math.abs(cardRect.width * shownZoom - launchSize.width) < 0.5
                                       && Math.abs(cardRect.height * shownZoom - launchSize.height) < 0.5
        readonly property real cardOpacity: fromIcon
                                            ? (morphSpring.target === 0 ? (landed ? 0 : 1) : 1)
                                            : Math.min(1, visibility * 1.6)
        readonly property var transforms: [zoomTransform, slideTransform]
        Scale {
            id: zoomTransform
            origin.x: motion.zoomOrigin.x - motion.host.x
            origin.y: motion.zoomOrigin.y - motion.host.y
            xScale: motion.shownZoom; yScale: motion.shownZoom
        }
        Translate { id: slideTransform; x: motion.shownX; y: motion.shownY }
        Spring { id: progressSpring; damping: 1; precision: 0.002; onRested: motion.restCheck() }
        Spring { id: offsetSpring; precision: 0.1; onRested: motion.restCheck() }
        Spring { id: zoomSpring; value: 1; target: 1; precision: 0.0005; onRested: motion.restCheck() }
        Spring { id: shiftSpring; precision: 0.1; onRested: motion.restCheck() }
        Spring { id: morphSpring; value: 1; target: 1; precision: 0.0008; onRested: motion.restCheck() }
        Spring { id: morphPosSpring; value: 1; target: 1; precision: 0.0008; onRested: motion.restCheck() }
        Spring { id: centerXSpring; precision: 0.05; onRested: motion.restCheck() }
        Spring { id: centerYSpring; precision: 0.05; onRested: motion.restCheck() }
        Spring { id: widthSpring; value: root.width; precision: 0.05; onRested: motion.restCheck() }
        Spring { id: heightSpring; value: root.height; precision: 0.05; onRested: motion.restCheck() }
        Spring { id: radiusSpring; precision: 0.01; onRested: motion.restCheck() }
        readonly property var springs: [progressSpring, offsetSpring, zoomSpring, shiftSpring, morphSpring, morphPosSpring, centerXSpring, centerYSpring, widthSpring, heightSpring, radiusSpring]
        readonly property bool running: progressSpring.running || offsetSpring.running || zoomSpring.running
                                        || shiftSpring.running || morphSpring.running || morphPosSpring.running || centerXSpring.running || centerYSpring.running || widthSpring.running || heightSpring.running || radiusSpring.running
        visible: false
        Component.onCompleted: progressSpring.jump(selected ? 1 : 0)
        // A page that left sideways returns to its rest position once hidden.
        function restCheck() {
            if (!running && selected && fromIcon) radiusSpring.jump(0)
            if (!shown && !running && shiftX !== 0) shiftSpring.jump(0)
            if (name === "lock" && !shown && !running && offset !== 0) offsetSpring.jump(0)
        }
        function travelStop() { for (const sp of springs) sp.stop() }
        function settle() {
            progressSpring.jump(selected ? 1 : 0)
            offsetSpring.jump(0)
            shiftSpring.jump(0)
            zoomSpring.jump(covered ? root.coveredZoom : 1)
            morphSpring.jump(fromIcon && !shown ? 0 : 1)
            morphPosSpring.jump(morph)
            launchPagerShift = root.pagerShift
            centerXSpring.jump(shown ? root.width / 2 : launchPoint.x)
            centerYSpring.jump(shown ? root.height / 2 : launchPoint.y)
            widthSpring.jump(shown ? root.width : launchSize.width)
            heightSpring.jump(shown ? root.height : launchSize.height)
            radiusSpring.jump(shown ? 0 : launchItem ? 22 : root.iconCornerRadius)
            closeBaked = false
            kick = {}
        }
        function move() {
            if (root.reducedMotion) { settle(); return }
            const spec = root.motionSpec(motion)
            const k = kick
            kick = {}
            const closing = spec.morph === 0 && fromIcon
            if (closing && roundingOpening) {
                const currentRadius = radiusSpring.value * root.openingCornerRadius(cornerProgress, 1) / cornerBlendStart
                roundingOpening = false
                radiusSpring.jump(currentRadius)
            }
            if (closing && (Math.abs(zoom - 1) > 0.002 || Math.abs(offset) > 0.5 || Math.abs(shiftX) > 0.5)) {
                const r = cardRect, z = shownZoom, o = zoomOrigin
                // Convert gesture velocity into the baked rect's size and
                // center coordinates BEFORE resetting its transforms. Otherwise
                // the flick's zoom/translation momentum is silently discarded.
                const centerX = r.x + r.width / 2, centerY = r.y + r.height / 2
                const zoomRate = k.zoom || 0
                const g = k.geometry || geometryVelocity()
                const velocityX = g.x * z + (centerX - o.x) * zoomRate + (k.shiftX || 0)
                const velocityY = g.y * z + (centerY - o.y) * zoomRate + (k.offset || 0)
                const velocityWidth = g.width * z + r.width * zoomRate
                const velocityHeight = g.height * z + r.height * zoomRate
                closeRadius = k.radius !== undefined ? k.radius : cardRadius * z
                radiusSpring.jump(closeRadius)
                closeFrom = Qt.rect(o.x + (r.x - o.x) * z + shownX, o.y + (r.y - o.y) * z + shownY, r.width * z, r.height * z)
                centerXSpring.jump(closeFrom.x + closeFrom.width / 2); centerYSpring.jump(closeFrom.y + closeFrom.height / 2)
                widthSpring.jump(closeFrom.width); heightSpring.jump(closeFrom.height)
                k.centerX = velocityX; k.centerY = velocityY
                k.width = velocityWidth; k.height = velocityHeight
                const dx = closeFrom.x + closeFrom.width / 2 - launchPoint.x
                const dy = closeFrom.y + closeFrom.height / 2 - launchPoint.y
                const distanceSquared = dx * dx + dy * dy
                k.morphPos = distanceSquared > 1 ? (velocityX * dx + velocityY * dy) / distanceSquared : 0
                const widthSpan = closeFrom.width - launchSize.width
                k.morph = Math.abs(widthSpan) > 1 ? r.width * zoomRate / widthSpan : 0
                closeBaked = true
                zoomSpring.jump(1); offsetSpring.jump(0); shiftSpring.jump(0)
                morphSpring.jump(1); morphPosSpring.jump(1)
                delete k.zoom; delete k.offset; delete k.shiftX
            }
            // Reopening while the pager moved: bake the current pager offset
            // into centerXSpring so the card expands smoothly from where it is.
            if (!closing && fromIcon && root.pagerShift !== launchPagerShift) {
                centerXSpring.value += (root.pagerShift - launchPagerShift)
                launchPoint = Qt.point(launchPoint.x + (root.pagerShift - launchPagerShift), launchPoint.y)
                launchPagerShift = root.pagerShift
            }
            // Reopening changes only targets; the shell-space pose stays intact.
            // A reversed return retains its baked shell-space geometry; do not
            // suddenly reapply opening bounds to an in-flight gesture pose.
            if (shown && progress === 0) {
                shiftSpring.jump(0)
                offsetSpring.jump(spec.fromOffset)
                zoomSpring.jump(spec.fromZoom)
                morphSpring.jump(spec.fromMorph)
                morphPosSpring.jump(spec.fromMorph)
                fromIcon = !!spec.origin
                closeBaked = false
                if (spec.origin) launchPoint = spec.origin
            }
            // Continue from a partial (dragged) reveal rather than restarting.
            if (spec.stagger && selected) root.staggerRequested(name, progress)
            progressSpring.go(selected ? 1 : 0, k.progress, spec.fade, 1)
            offsetSpring.go(spec.offset, k.offset, spec.response, spec.damping)
            zoomSpring.go(spec.zoom, k.zoom, spec.response, spec.damping)
            shiftSpring.go(spec.shiftX, k.shiftX, spec.response, spec.damping)
            const fastClose = closing ? root.highVelocityFactor(root.lastFlickSpeed) : 0
            const depthVelocity = closing ? Math.min(1, Math.max(0, root.lastFlickSpeed) / 4000) : 0
            // Opening still lets position lead slightly. Icon closes shrink
            // earlier, then travel into place on the unchanged position spring.
            // Widgets retain their coordinated canvas return.
            // Fast icon exits dive more decisively into depth; the independent
            // position spring still owns the overall return timing.
            const closeSizeResponse = spec.response * (launchItem ? 0.90 - 0.05 * fastClose : 0.72 / (1 + 0.8 * depthVelocity))
            const closePosResponse = spec.response
            const openPosResponse = spec.response * 0.90
            if (closing) {
                const closeSizeDamping = 1 - 0.08 * fastClose
                morphSpring.go(0, k.morph, closeSizeResponse, closeSizeDamping)
                morphPosSpring.go(0, k.morphPos, closePosResponse, 1)
            } else {
                morphSpring.go(spec.morph, k.morph, spec.response, spec.damping)
                // Progress remains public for face handoff and landing tests.
                morphPosSpring.go(spec.morph, k.morphPos, openPosResponse, 1)
            }
            if (fromIcon) {
                // Initialize only after the launch source and geometry are in
                // place. Stale fullscreen progress must not amplify rounding.
                if (!closing && !roundingOpening) {
                    cornerBlendStart = Math.max(0.000001, root.openingCornerRadius(cornerProgress, 1))
                    roundingOpening = true
                }
                // Opening holds the captured (or reversed) radius in pixels.
                // Flatten only when every fullscreen channel has handed off.
                // Closing matches sizeResponse so corner radius shrinks smoothly
                // in lockstep with the card width.
                const posResponse = closing ? closePosResponse : openPosResponse
                const sizeResponse = closing ? closeSizeResponse : spec.response
                const sizeDamping = closing ? (launchItem ? 1 : 1 - 0.08 * fastClose) : spec.damping
                if (closing) radiusSpring.go(launchItem ? 22 : root.iconCornerRadius, null, sizeResponse, 1)
                else radiusSpring.jump(radiusSpring.value)
                // Gentle ColorOS glide path: straight when aligned with the icon,
                // subtle natural arc when off-center, never firing upward.
                const relDx = closing ? (launchPoint.x - centerXSpring.value) : 0
                const relDy = closing ? (launchPoint.y - centerYSpring.value) : 0
                const horizCurve = Math.min(1, Math.abs(relDx) / (root.width * 0.3))
                const vertCurve = Math.min(1, Math.abs(relDy) / (root.height * 0.25))
                const curveFactor = closing && launchItem ? horizCurve * vertCurve : 0
                const iconBelow = relDy > 0
                const posResponseX = closing ? posResponse * (iconBelow ? (1 + 0.14 * curveFactor) : (1 - 0.10 * curveFactor)) : posResponse
                const posResponseY = closing ? posResponse * (iconBelow ? (1 - 0.12 * curveFactor) : (1 + 0.10 * curveFactor)) : posResponse
                // Preserve exact velocity on interrupted mid-opening gestures;
                // on settled closes never fire the icon upward past its slot.
                const hasOpenVel = closing && k.geometry && (Math.abs(k.geometry.x) + Math.abs(k.geometry.y) + Math.abs(k.geometry.width) + Math.abs(k.geometry.height) > 1)
                // Keep the released pose, but put a settled app's flick into
                // shrinking depth, not an upward/sideways throw. Interrupted
                // launches retain their geometry velocity for smooth reversal.
                const depthClose = closing && !launchItem && !hasOpenVel
                const closeVelocityX = depthClose ? 0 : k.centerX
                const closeVelocityY = depthClose ? 0 : closing && !hasOpenVel && k.centerY !== undefined && k.centerY < 0
                    ? 0
                    : k.centerY
                // For a critically damped widget, v >= -omega * displacement
                // guarantees monotonic size convergence. Limit only the release
                // impulse, never the rendered geometry (which causes a plateau
                // and snap). Preserve geometry velocity on interrupted launches.
                const widgetSettle = closing && launchItem && !hasOpenVel
                const omega = 2 * Math.PI / Math.max(0.05, sizeResponse)
                const closeVelocityW = widgetSettle && k.width !== undefined
                    ? Math.max(k.width, -omega * Math.max(0, widthSpring.value - launchSize.width))
                    : depthClose && k.width !== undefined ? k.width * 0.6 : k.width
                const closeVelocityH = widgetSettle && k.height !== undefined
                    ? Math.max(k.height, -omega * Math.max(0, heightSpring.value - launchSize.height))
                    : depthClose && k.height !== undefined ? k.height * 0.6 : k.height
                centerXSpring.go(closing ? launchPoint.x : root.width / 2, closeVelocityX, posResponseX, 1)
                centerYSpring.go(closing ? launchPoint.y : root.height / 2, closeVelocityY, posResponseY, 1)
                widthSpring.go(closing ? launchSize.width : root.width, closeVelocityW, sizeResponse, sizeDamping)
                heightSpring.go(closing ? launchSize.height : root.height, closeVelocityH, sizeResponse, sizeDamping)
            }
        }
        onShownChanged: move()
        onCoveredChanged: move()
        Connections {
            target: root
            function onReducedMotionChanged() { if (root.reducedMotion) motion.settle() }
            function onHomeOrderChanged() {
                if (motion.fromIcon && motion.morphTarget === 0 && motion.active) { root.aimReturn(motion, motion.name); motion.move() }
            }
        }
    }
    // Simultaneous arrival: every item in a group starts at once, displaced
    // outward from the screen centre in proportion to its distance (items near
    // the edges travel further) and slightly enlarged, then all converge on one
    // shared bouncy spring, so they land together with a small overshoot.
    component Arrival: Item {
        id: arrival
        property string page: ""
        property Item item: parent
        property real spread: page === "home" ? 0.12 : page === "quick" ? 0.18 : 0.12
        // Extra scale at the start of the arrival (home icons grow in from 1.3).
        property real grow: page === "home" ? 0.08 : page === "quick" ? 0.08 : 0
        property real dx: 0
        property real dy: 0
        property alias value: arriveSpring.value
        // While a page is being revealed by a finger, its items converge with it.
        // A pinned item stays put (e.g. the icon an app card is flying into).
        property bool pinned: false
        // Pinned items skip the arrival entirely, so releasing the pin never
        // reveals a half-finished fly-in.
        onPinnedChanged: if (pinned) arriveSpring.jump(1)
        readonly property bool tracking: page !== "" && page === root.trackingPage && !root.reducedMotion
        readonly property real pull: pinned ? 0 : tracking ? 1 - root.trackingPeek : 1 - value
        readonly property real zoom: 1 + grow * pull
        visible: false
        function measure() {
            const c = item.mapToItem(root, item.width / 2, item.height / 2)
            dx = (c.x - root.width / 2) * spread
            dy = (c.y - root.height / 2) * spread
        }
        Spring { id: arriveSpring; value: 1; target: 1; response: 0.42; damping: 0.94; precision: 0.0008 }
        Connections {
            target: root
            function onArrivalPrepare(name) {
                if (name === arrival.page && arrival.item && !arriveSpring.running) arrival.measure()
            }
            function onStaggerRequested(name, from) {
                if (name !== arrival.page || root.reducedMotion || !arrival.item) return
                if (arrival.pinned) { arriveSpring.jump(1); return }
                if (from === 0) arrival.measure()
                arriveSpring.jump(from)
                arriveSpring.go(1)
            }
            function onReducedMotionChanged() { if (root.reducedMotion) arriveSpring.jump(1) }
        }
    }
    // Press: sinks quickly with no bounce; release springs back with overshoot.
    component PressMotion: Item {
        id: press
        required property bool down
        property real depth: 0.96
        property alias value: pressSpring.value
        visible: false
        Spring { id: pressSpring; value: 1; target: 1; precision: 0.0005 }
        onDownChanged: root.reducedMotion ? pressSpring.jump(1) : down ? pressSpring.go(depth, null, 0.16, 1) : pressSpring.go(1, null, 0.24, 0.8)
        Connections {
            target: root
            function onReducedMotionChanged() { if (root.reducedMotion) pressSpring.jump(1) }
        }
    }
    component ColorMotion: Item {
        id: feedback
        required property color destination
        property color from: destination
        property color to: destination
        readonly property color value: Qt.rgba(from.r + (to.r - from.r) * mix.value, from.g + (to.g - from.g) * mix.value,
                                               from.b + (to.b - from.b) * mix.value, from.a + (to.a - from.a) * mix.value)
        visible: false
        Spring { id: mix; value: 1; target: 1; precision: 0.002 }
        onDestinationChanged: {
            from = value; to = destination
            mix.jump(0); mix.go(1, null, 0.32, 1)
        }
    }
    // App window. Its geometry follows PageMotion.cardRect, so on launch it grows
    // out of the tapped icon (at first it is only the icon; its surface and
    // content fill in as it grows) and on close it shrinks back into it. The
    // content is laid out at full screen size and uniformly scaled to the card.
    component AppCard: Rectangle {
        id: card
        required property string name
        property color surfaceColor: root.backgroundColor
        // Artwork and content belong to the same opaque surface. Average both
        // expansion axes so wide widgets (e.g. 4x2 Weather)
        // and square icons expand and reveal with the exact same smooth curve.
        readonly property real surfaceProgress: {
            if (!cardMotion.fromIcon) return 1
            const wp = (pose.width - cardMotion.launchSize.width) / Math.max(1, root.width - cardMotion.launchSize.width)
            const hp = (pose.height - cardMotion.launchSize.height) / Math.max(1, root.height - cardMotion.launchSize.height)
            return Math.max(0, Math.min(1, (wp + hp) * 0.5))
        }
        // Large widget faces need a longer handoff than tiny app icons. Keep
        // their recognisable layout visible while the card changes aspect.
        readonly property real revealProgress: Math.min(1, surfaceProgress / (cardMotion.launchItem ? 0.55 : 0.28))
        readonly property real fill: taskTransition ? 1 : revealProgress * revealProgress * (3 - 2 * revealProgress)
        readonly property alias motion: cardMotion
        readonly property real faceOpacity: cardMotion.fromIcon ? 1 - fill : 0
        property bool contentLoaded: true
        default property Component content
        readonly property Item contentSurface: inner.item
        readonly property bool taskTransition: root.taskTransitionActive && root.taskTransitionApp === card.name
        readonly property rect pose: taskTransition ? root.taskTransitionRect : cardMotion.cardRect
        x: pose.x; y: pose.y; width: pose.width; height: pose.height
        // Keep the closing icon/card above Home (and its search pill) while it
        // flies back into its slot, and above the fading launcher when opened from Search/App Library.
        z: taskTransition || (root.recentsActive && root.page === "home" && cardMotion.fromIcon && cardMotion.active) ? 4.6
                          : cardMotion.selected ? 2.65 : (cardMotion.fromIcon && cardMotion.active ? 1.4 : 0.5)
        color: "transparent"
        radius: taskTransition ? 28 * Math.max(0, Math.min(1, (root.width - width) / (root.width * 0.24))) : cardMotion.cardRadius
        clip: true
        layer.enabled: root.ccBlurWarm && cardMotion.shown
        layer.effect: BackdropBlur {
            blur: root.controlCenterBlur
            saturation: 0.25 * root.controlCenterBlur
            brightness: -0.04 * root.controlCenterBlur
        }
        visible: cardMotion.active && (!root.recentsOpen || taskTransition)
        enabled: cardMotion.selected && !root.recentsActive
        opacity: taskTransition ? 1 : cardMotion.cardOpacity
        transform: taskTransition ? [] : cardMotion.transforms
        PageMotion { id: cardMotion; objectName: card.name + "Motion"; name: card.name; host: card }
        // `clip` only clips to the square bounds, so the app's own background
        // and the icon/widget face would paint square corners over the
        // rounded card. While the card has any corner radius its whole body
        // is masked to the rounded shape (off at full screen: no cost then).
        Item {
            id: cardMask
            objectName: card.name + "CardMask"
            anchors.fill: parent
            visible: false
            layer.enabled: body.layer.enabled
            // Crossfade the squircle and rounded-rect masks while guaranteeing
            // at least one shape is at opacity 1.0 at all times, so the card
            // interior never dips semi-transparent during the morph.
            readonly property real iconBlend: cardMotion.launchItem ? 0 : 1 - Math.min(1, card.surfaceProgress / 0.16)
            Rectangle { anchors.fill: parent; radius: card.radius; opacity: Math.min(1, (1 - cardMask.iconBlend) * 2); color: "white" }
            Shape {
                anchors.fill: parent
                opacity: Math.min(1, cardMask.iconBlend * 2)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    scale: Qt.size(cardMask.width, cardMask.height)
                    fillColor: "white"
                    PathSvg { path: root.squirclePath }
                }
            }
        }
        Item {
            id: body
            objectName: card.name + "Body"
            anchors.fill: parent
            // Keep all four corners masked until they have actually flattened,
            // including spring overshoot around full-screen dimensions.
            layer.enabled: card.visible && (card.radius > 0.01 || Math.abs(card.width - root.width) > 0.5 || Math.abs(card.height - root.height) > 0.5
                                            || cardMotion.shownZoom < 0.999 || Math.abs(cardMotion.shownX) > 0.5
                                            || Math.abs(cardMotion.shownY) > 0.5)
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: cardMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
                autoPaddingEnabled: false
            }
            Rectangle {
                objectName: card.name + "Surface"
                anchors.fill: parent
                color: card.surfaceColor
            }
            // Extend the weather widget's own sky behind its contained canvas,
            // not the unrelated app blue. The app fades over it as one surface.
            Rectangle {
                anchors.fill: parent
                visible: cardMotion.launchItem !== null && card.name === "weather"
                opacity: card.faceOpacity
                gradient: Gradient {
                    GradientStop { position: 0; color: AppStyle.weatherTop(weatherView.cond) }
                    GradientStop { position: 1; color: AppStyle.weatherBottom(weatherView.cond) }
                }
            }
        Loader {
            id: inner
            objectName: card.name + "Content"
            width: root.width; height: root.height
            transformOrigin: Item.TopLeft
            // Fill the changing viewport uniformly; width-only scaling leaves
            // empty top/bottom bands on square and landscape widget launches.
            scale: Math.max(card.width / root.width, card.height / root.height)
            x: (card.width - root.width * scale) / 2
            y: (card.height - root.height * scale) / 2
            opacity: card.fill
            active: card.contentLoaded
            sourceComponent: card.content
        }
        ShaderEffectSource {
            id: widgetFace
            objectName: card.name + "WidgetFace"
            anchors.centerIn: parent
            // Widgets contain information, not decorative icon artwork: keep
            // their whole canvas visible rather than cropping forecast columns
            // or clock hands as the card changes from landscape to portrait.
            readonly property real fitScale: sourceItem ? Math.min(card.width / Math.max(1, sourceItem.width), card.height / Math.max(1, sourceItem.height)) : 1
            width: sourceItem ? sourceItem.width * fitScale : 0
            height: sourceItem ? sourceItem.height * fitScale : 0
            sourceItem: cardMotion.launchItem
            live: true
            hideSource: !root.reducedMotion && sourceItem !== null && card.visible && cardMotion.fromIcon && !cardMotion.landed
            opacity: sourceItem ? card.faceOpacity : 0
            visible: sourceItem !== null
        }
        // Keep the app surface opaque inside the card mask, and render the icon
        // aspect-preserved at cover scale inside that same mask so there are
        // never blank white bands above/below the icon during the handoff.
        ShaderEffectSource {
            objectName: card.name + "SharedIconFace"
            anchors.centerIn: parent
            width: Math.max(card.width, card.height); height: width
            sourceItem: !cardMotion.launchItem && cardMotion.session && cardMotion.session.externalIcon ? cardMotion.session.face : null
            live: true
            hideSource: !root.reducedMotion && sourceItem !== null && card.visible && cardMotion.fromIcon && !cardMotion.landed
            opacity: sourceItem ? card.faceOpacity : 0
            visible: sourceItem !== null
        }
        AppIcon {
            objectName: card.name + "IconFace"
            anchors.centerIn: parent
            size: Math.max(card.width, card.height)
            app: card.name
            opacity: cardMotion.launchItem || (cardMotion.session && cardMotion.session.externalIcon) ? 0 : card.faceOpacity
            visible: opacity > 0
        }
        }
        // Launched from a widget: the card's face *is* that widget (a live
        // copy), and the real widget is hidden while the card is out, so the
        // widget itself grows into the app and shrinks back into its slot.
    }
    component Copy: Text {
        color: root.foreground
        font.family: root.typeface
        font.pixelSize: root.bodySize
        wrapMode: Text.WordWrap
    }
    component Action: Button {
        id: action
        property string symbol: ""
        property bool primary: false
        property bool compact: false
        property bool subtle: false
        property real pressDepth: 0.96
        property string staggerPage: ""
        property bool pinArrival: false
        property color ink: root.foreground
        implicitHeight: 48
        implicitWidth: 96
        padding: 12
        hoverEnabled: true
        scale: actionPress.value * actionStagger.zoom
        opacity: actionStagger.pinned ? 1 : actionStagger.value
        transform: Translate { x: actionStagger.dx * actionStagger.pull; y: actionStagger.dy * actionStagger.pull }
        PressMotion { id: actionPress; down: action.down; depth: action.pressDepth }
        Arrival { id: actionStagger; page: action.staggerPage; pinned: action.pinArrival }
        Accessible.name: text
        Accessible.description: "Native shell prototype control"
        function activateFromKeyboard() {
            if (checkable) toggle()
            clicked()
        }
        Keys.onReturnPressed: activateFromKeyboard()
        Keys.onEnterPressed: activateFromKeyboard()
        background: Rectangle {
            radius: 18
            color: actionColor.value
            ColorMotion { id: actionColor; destination: action.down ? "#dbe5f3" : action.subtle ? "transparent" : action.primary ? root.blue : action.checkable && action.checked ? "#dbe5f3" : root.panelColor }
            border.width: action.activeFocus ? 2 : 0
            border.color: root.blue
        }
        contentItem: Item {
          Row {
            x: action.compact || action.primary ? (parent.width - width) / 2 : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: action.compact ? 0 : 10
            SignalIcon {
                visible: action.symbol !== ""
                width: visible ? 24 : 0; height: 24
                anchors.verticalCenter: parent.verticalCenter
                symbol: action.symbol
                ink: action.primary ? "white" : action.ink
            }
            Text {
                visible: !action.compact
                text: action.text
                color: action.primary ? "white" : root.foreground
                font.family: root.typeface
                font.pixelSize: root.bodySize
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
          }
        }
    }
    // Control-center toggle. "wide": a long rounded tile with icon, title
    // and state; otherwise a round button with its label underneath.
    // Control-center tile. Round (fills its square cell), wide (a pill with an
    // icon badge and title/state), or bare (just a glyph, for media controls).
    component DemoTile: Button {
        id: tile
        property string symbol
        property string title
        property string subtitle: checked ? "On" : "Off"
        property bool wide: false
        property bool bare: false
        property bool demoToggle: true
        property real glyph: bare ? 30 : wide ? 20 : 26
        implicitWidth: wide ? 150 : 64
        implicitHeight: 64
        checkable: demoToggle
        scale: tilePress.value
        PressMotion { id: tilePress; down: tile.down; depth: tile.bare ? 0.82 : 0.9 }
        Accessible.name: title + (demoToggle ? ", demo " + (checked ? "on" : "off") : "")
        Keys.onReturnPressed: { if (demoToggle) toggle(); clicked() }
        Keys.onEnterPressed: { if (demoToggle) toggle(); clicked() }
        ColorMotion { id: tileColor; destination: tile.checked ? root.blue : tile.down ? "#59ffffff" : "#33ffffff" }
        background: GlassSurface {
            readonly property real d: Math.min(tile.width, tile.height)
            x: tile.wide ? 0 : (tile.width - width) / 2; y: (tile.height - height) / 2
            width: tile.wide ? tile.width : d; height: tile.wide ? tile.height : d
            radius: tile.wide ? height / 2.2 : d / 2
            tint: tile.bare ? (tile.down ? "#26ffffff" : "transparent") : tile.wide ? (tile.down ? "#59000000" : "#40000000") : tileColor.value
            border.width: tile.activeFocus ? 2 : 0
            border.color: "#ffffff"
        }
        contentItem: Item {
            Rectangle {
                id: badge
                visible: tile.wide
                x: 10; y: (tile.height - height) / 2
                width: Math.min(44, tile.height - 16); height: width; radius: width / 2
                color: tileColor.value
            }
            SignalIcon {
                id: tileIcon
                x: tile.wide ? badge.x + (badge.width - width) / 2 : (tile.width - width) / 2
                y: (tile.height - height) / 2
                width: tile.glyph; height: tile.glyph
                symbol: tile.symbol; ink: "#ffffff"
                // A small pop when the state flips.
                scale: tilePop.value
                Spring { id: tilePop; value: 1; target: 1; precision: 0.0005 }
                Connections {
                    target: tile
                    function onCheckedChanged() { tilePop.go(1, 3.2, 0.38, 0.55) }
                }
            }
            Column {
                visible: tile.wide
                x: badge.x + badge.width + 10; width: tile.width - x - 10
                anchors.verticalCenter: parent.verticalCenter
                Copy { width: parent.width; text: tile.title; font.weight: Font.DemiBold; color: "#ffffff"; font.pixelSize: 14; elide: Text.ElideRight }
                Copy { width: parent.width; text: tile.subtitle; font.pixelSize: 12; color: "#b3ffffff"; elide: Text.ElideRight }
            }
        }
    }
    // Tall rounded slider that fills from the bottom (HyperOS style); the
    // fill follows the finger directly and springs on taps/keys, and the
    // whole slider swells slightly while held.
    component TallSlider: Slider {
        id: ts
        property string symbol
        orientation: Qt.Vertical
        padding: 0
        scale: holdSwell.value
        PressMotion { id: holdSwell; down: ts.pressed; depth: 1.04 }
        Spring { id: fillSpring; precision: 0.001 }
        Component.onCompleted: fillSpring.jump(position)
        // Left/right adjust too, not just up/down.
        Keys.onRightPressed: { increase(); moved() }
        Keys.onLeftPressed: { decrease(); moved() }
        onPositionChanged: ts.pressed ? fillSpring.jump(position) : fillSpring.go(position, null, 0.32, 0.86)
        background: GlassSurface {
            radius: width / 2.4; tint: "#40000000"; clip: true
            border.width: ts.activeFocus ? 2 : 0; border.color: "#ffffff"
            Rectangle {
                y: parent.height * (1 - Math.max(0, Math.min(1, fillSpring.value)))
                width: parent.width; height: parent.height - y
                radius: parent.radius
                color: "#f2ffffff"
                // Square off the top edge once the fill is taller than the corner.
                Rectangle { width: parent.width; height: Math.max(0, Math.min(parent.radius, parent.height - parent.radius)); color: parent.color }
            }
        }
        handle: Item {}
        contentItem: Item {
            SignalIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - 40
                width: 24; height: 24; symbol: ts.symbol
                ink: fillSpring.value > 0.18 ? "#202e3c" : "#ffffff"
            }
        }
    }
    // Frosted glass: a live, blurred and slightly saturated copy of whatever
    // `backdrop` shows behind this item, clipped to a rounded shape and tinted.
    // The covered region is re-measured every frame while visible, so it stays
    // correct through zooms, arrivals and gestures. Padding around the sampled
    // region keeps the blur from darkening at the edges.
    component GlassSurface: Rectangle {
        id: glass
        property color tint: "#33ffffff"
        property Item backdrop: homeWallpaper
        color: tint.a >= 0.999 ? tint : "transparent"
        Frost {
            objectName: "glassBackdrop"
            visible: glass.tint.a > 0.001 && glass.tint.a < 0.999
            anchors.fill: parent
            z: -1
            radius: glass.radius
            tint: glass.tint
            backdrop: glass.backdrop
        }
    }
    component Frost: Item {
        id: frost
        property Item backdrop: homeWallpaper
        property real radius: 0
        property color tint: "#33ffffff"
        property real blurAmount: 1
        readonly property real pad: 40
        property rect area: Qt.rect(0, 0, 1, 1)
        function measure() {
            if (!backdrop) return
            const a = mapToItem(backdrop, -pad, -pad), b = mapToItem(backdrop, width + pad, height + pad)
            const r = Qt.rect(a.x, a.y, Math.max(1, b.x - a.x), Math.max(1, b.y - a.y))
            if (r !== area) area = r
        }
        MotionPulse { active: frost.visible && frost.opacity > 0; onFrame: frost.measure() }
        Component.onCompleted: measure()
        Item {
            id: frostBody
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: frostMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            ShaderEffectSource {
                id: frostSource
                sourceItem: frost.backdrop
                sourceRect: frost.area
                live: true
                visible: false
            }
            MultiEffect {
                x: -frost.pad; y: -frost.pad
                width: frost.width + 2 * frost.pad; height: frost.height + 2 * frost.pad
                source: frostSource
                autoPaddingEnabled: false
                blurEnabled: true
                blur: frost.blurAmount
                blurMax: 48
                saturation: 0.35
            }
            Rectangle { anchors.fill: parent; color: frost.tint }
        }
        Item {
            id: frostMask
            anchors.fill: parent
            layer.enabled: true
            visible: false
            Rectangle { anchors.fill: parent; radius: frost.radius; color: "black" }
        }
    }
    // Control center blur: apps only blur behind Control Center, never behind
    // the Home Search/App Library overlay they are launching out of.
    readonly property real controlCenterBlur: quickMotion.visibility
    property bool ccBlurWarm: false
    onControlCenterBlurChanged: if (controlCenterBlur > 0.005) { ccBlurWarm = true; ccBlurCool.stop() } else ccBlurCool.restart()
    Timer { id: ccBlurCool; interval: 1500; onTriggered: root.ccBlurWarm = false }
    readonly property real quickBlur: Math.max(quickMotion.visibility, Math.min(1, launcherReveal))
    // Blur layers stay alive for a moment after the blur ends, so a quick
    // reopen does not pay for re-creating offscreen buffers (a visible hitch).
    property bool blurWarm: false
    onQuickBlurChanged: if (quickBlur > 0.005) { blurWarm = true; blurCool.stop() } else blurCool.restart()
    Timer { id: blurCool; interval: 1500; onTriggered: root.blurWarm = false }
    component BackdropBlur: MultiEffect {
        autoPaddingEnabled: false
        blurEnabled: true
        blur: root.quickBlur
        blurMax: 64
        blurMultiplier: 0.4
        saturation: 0.25 * root.quickBlur
        brightness: -0.04 * root.quickBlur
    }
    // Artwork and press dim share the exact generated cubic outline.
    readonly property string squirclePath: IconShape.path
    component AppIcon: IconSurface {
        id: appIcon
        size: root.appIconSize
        source: root.iconSource(app)
        now: root.now
        typeface: root.typeface
        // All copies use the same cache key and sufficient resolution for the
        // largest transition face, independent of the current animated size.
        rasterSize: Math.min(2048, Math.max(512, Math.ceil(Math.max(root.width, root.height) * Screen.devicePixelRatio)))
        readonly property var spec: root.appIcons[app] || { glyph: "grid", top: "#777777", bottom: "#444444" }
    }
    // Launcher icon in the dock.
    component AppTile: Action {
        id: appTile
        property string destination
        // An app card is flying back into the dock: the dock is its target, so
        // it stays put (no radial fly-in) and the card lands on a still icon.
        pinArrival: root.dockReturning || launchedHere
        property bool dock: false
        readonly property real iconSize: root.appIconSize
        // Icon centre in tile coordinates: where the app card grows from.
        readonly property point iconCenter: Qt.point(width / 2, topPadding + iconSize / 2)
        implicitWidth: dock ? 66 : 76
        implicitHeight: dock ? 66 : 76
        padding: 0
        topPadding: (implicitHeight - iconSize) / 2
        pressDepth: 0.9
        // Grid tiles place themselves from root.homeLayout (dock tiles sit in
        // the dock row); a tile not on the grid is hidden (App Library only).
        readonly property var slot: root.homeLayout[destination]
        visible: dock || slot !== undefined
        x: tileX.value
        y: tileY.value
        MotionFollow { id: tileX; destination: appTile.dock || !appTile.slot ? 0 : homeContent.cellX(appTile.slot.c) + tileDrag.activeTranslation.x; animated: !appTile.dock && !tileDrag.active && root.homeEditing; reducedMotion: root.reducedMotion; response: 0.32; damping: 0.85 }
        MotionFollow { id: tileY; destination: appTile.dock || !appTile.slot ? 0 : homeContent.cellY(appTile.slot.r) + tileDrag.activeTranslation.y; animated: !appTile.dock && !tileDrag.active && root.homeEditing; reducedMotion: root.reducedMotion; response: 0.32; damping: 0.85 }
        z: tileDrag.active ? 5 : 0
        // Jiggle mode: every icon wobbles slightly out of phase.
        readonly property real phase: destination.length * 1.7 + (dock ? 3 : 0)
        rotation: root.homeEditing && !tileDrag.active ? 1.6 * Math.sin(root.wiggleT * 19 + phase) : 0
        onClicked: {
            if (root.homeEditing) return
            root.launchTile = appTile
            root.openPage(destination, mapToItem(root, iconCenter.x, iconCenter.y))
        }
        onPressAndHold: if (!root.homeEditing) root.showQuickActions(destination, "", appTile)
        DragHandler {
            id: tileDrag
            target: null
            enabled: root.homeEditing && !appTile.dock
            onActiveChanged: if (!active) root.dropHomeItem(appTile.destination, Qt.point(appTile.x + appTile.width / 2, appTile.y + appTile.height / 2))
        }
        // Red notification badge (count of this app's notifications).
        Rectangle {
            objectName: appTile.destination + "Badge"
            readonly property int count: root.badgeCount(appTile.destination)
            visible: count > 0 && !root.homeEditing && appTile.cover < 0.5
            x: appTile.width / 2 + appTile.iconSize / 2 - width + 7; y: appTile.topPadding - 6
            width: Math.max(20, badgeText.implicitWidth + 10); height: 20; radius: 10; color: "#ff3b30"
            z: 2
            Text { id: badgeText; anchors.centerIn: parent; text: parent.count; color: "#ffffff"; font.family: root.typeface; font.pixelSize: 12; font.weight: Font.DemiBold }
        }
        // Jiggle-mode minus: removes the app from the home grid.
        Rectangle {
            objectName: appTile.destination + "Remove"
            visible: root.homeEditing && !appTile.dock
            x: appTile.width / 2 - appTile.iconSize / 2 - 7; y: appTile.topPadding - 7
            width: 22; height: 22; radius: 11; color: "#e6d1d1d6"
            z: 2
            Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "#1c1c1e" }
            TapHandler { margin: 10; onTapped: root.removeHomeItem(appTile.destination) }
        }
        // While this tile's app card is out, the card *is* the icon: the tile
        // stays hidden until the card has physically arrived on it (size and
        // position), then the two swap in one frame. At that point they are
        // pixel-identical, so the icon visibly travels home rather than
        // fading in at its slot while the card is still on its way.
        readonly property PageMotion appMotion: root.motionFor(destination)
        readonly property bool launchedHere: root.launchTile === appTile && appMotion.fromIcon
                                             && (appMotion.active || appMotion.closeProgress > 0.07)
        readonly property real cover: launchedHere && !appMotion.landed ? 1 : 0
        // Landing: every landing gets a small, clearly visible squish-and-spring
        // (a minimum dip even at ~zero speed), like iOS settling an icon. The
        // card's shrinking speed adds to the dip and is capped so a fast flick
        // never looks cartoonish.
        property bool landed: true
        onCoverChanged: if (cover > 0.5) landed = false
        // The hand-off happens only once the card has shrunk to exactly icon
        // size and gone (morph ~ 0). The icon then *continues* the card's
        // motion: it starts at full size moving with the card's shrink rate
        // (scale/s, capped), sinks, springs past 1 and settles, so there is
        // no size jump between the last card frame and the first icon frame.
        readonly property bool cardHome: appMotion.landed
        // Direction the card is travelling as it comes home (smoothed screen
        // motion of its centre), so the landing follows the gesture.
        property point lastCard: Qt.point(0, 0)
        property real approachX: 0
        property real approachY: 0
        readonly property point cardCentre: launchedHere ? appMotion.screenCentre : Qt.point(0, 0)
        onLaunchedHereChanged: { lastCard = appMotion.screenCentre; approachX = 0; approachY = 0 }
        onCardCentreChanged: {
            if (!launchedHere || appMotion.morphTarget !== 0) return
            approachX = approachX * 0.7 + (cardCentre.x - lastCard.x) * 0.3
            approachY = approachY * 0.7 + (cardCentre.y - lastCard.y) * 0.3
            lastCard = cardCentre
        }
        onCardHomeChanged: {
            if (!cardHome || landed) return
            landed = true
            // No second animation owner: reveal only after the moving surface
            // has settled at the exact source geometry.
            landSpring.jump(1); landX.jump(0); landY.jump(0)
            root.lastFlickSpeed = 0
        }
        Spring { id: landSpring; value: 1; target: 1; precision: 0.0005 }
        Spring { id: landX; precision: 0.05 }
        Spring { id: landY; precision: 0.05 }
        ColorMotion { id: tileDim; destination: appTile.down ? "#ffffff" : "#000000" }
        background: Rectangle {
            radius: 16
            color: appTile.hovered && !appTile.down ? "#14ffffff" : "transparent"
            border.width: appTile.activeFocus ? 2 : 0; border.color: "#ffffff"
        }
        contentItem: Column {
            spacing: 6
            AppIcon {
                size: appTile.iconSize
                anchors.horizontalCenter: parent.horizontalCenter
                app: appTile.destination
                dim: tileDim.value.r
                opacity: 1 - appTile.cover
                scale: landSpring.value
                transform: Translate { objectName: "landShift"; x: landX.value; y: landY.value }
            }
        }
    }

    // Top bar: the system status pill (signal, Wi-Fi, sound, battery) sits in
    // the top-left corner and opens quick settings, the clock is centred, and
    // nothing else competes with them. Transparent over the wallpaper, black on apps.
    Item {
        id: topBar
        objectName: "topBar"
        z: 5
        width: parent.width; height: 32
        opacity: 1 - root.lockOpacity
        visible: opacity > 0.01
        enabled: !root.locked
        // Full-width and transparent: the bar belongs to whatever is behind
        // it. Its ink follows the page (light over the wallpaper and terminal,
        // dark over light apps); clock and status sit together on the right.
        component BarButton: Action {
            id: barButton
            property bool lit: false
            y: 0; height: 44
            padding: 0
            pressDepth: 0.94
            // Only the top 32 px are drawn; the rest extends the touch target.
            background: Item {
                Rectangle {
                    y: 3; width: parent.width; height: 26; radius: 13
                    color: Qt.rgba(root.chromeInk.r, root.chromeInk.g, root.chromeInk.b,
                                   barButton.down || barButton.lit ? 0.18 : barButton.hovered ? 0.1 : 0)
                    border.width: barButton.activeFocus ? 2 : 0; border.color: root.chromeInk
                }
            }
        }
        BarButton {
            id: statusButton
            objectName: "quickButton"
            x: 6; width: statusRow.width + 20
            text: "Quick settings"
            lit: root.page === "quick"
            Accessible.description: "Wi-Fi, sound and system controls (demo)"
            onClicked: root.page === "quick" ? root.goBack() : root.openPage("quick")
            contentItem: Item {
                Row {
                    id: statusRow
                    x: 10; height: 32
                    spacing: 7
                    SignalIcon { y: 8; width: 16; height: 16; ink: root.chromeInk; symbol: "signal" }
                    SignalIcon { y: 8; width: 16; height: 16; ink: root.chromeInk; symbol: root.wifiDemo ? "wifi" : "wifi-off" }
                    SignalIcon { y: 8; width: 16; height: 16; ink: root.chromeInk; symbol: root.soundDemo ? "sound" : "sound-off" }
                    SignalIcon { y: 8; width: 16; height: 16; ink: root.chromeInk; symbol: "battery" }
                }
            }
        }
        // Weekday, date and time on the right.
        Text {
            objectName: "topBarClock"
            anchors.right: parent.right; anchors.rightMargin: 16
            height: 32; verticalAlignment: Text.AlignVCenter
            text: Qt.formatDate(root.now, "ddd d MMM") + "  " + root.timeText
            color: root.chromeInk
            font.family: root.typeface; font.pixelSize: 13; font.weight: Font.DemiBold
        }
    }

    Item {
        id: lockPage
        objectName: "lockPage"
        // As a cover sheet it slides over the page it covers.
        z: root.coverReturn !== "" || root.gesture === "notify" ? 4 : 1
        visible: lockMotion.active
        enabled: lockMotion.selected
        opacity: root.lockOpacity
        transform: lockMotion.transforms
        PageMotion { id: lockMotion; objectName: "lockMotion"; name: "lock"; host: lockPage; extraY: root.lockDrag }
        // Clock rows arrive in sequence and lag slightly behind an unlock drag.
        Arrival { id: lockDateIn; item: lockDateText; page: "lock" }
        Arrival { id: lockHoursIn; item: lockHoursText; page: "lock" }
        Arrival { id: lockMinutesIn; item: lockMinutesText; page: "lock" }
        readonly property real clockLag: -root.lockDrag * 0.35
        anchors.fill: parent
        // Solid base so the sheet never shows the page beneath it.
        Rectangle { anchors.fill: parent; color: "#3d4f63" }
        // Same wallpaper as home (built-in or the user's own), same crop, with
        // a light blur and the lock's night grade so the clock stays legible.
        Image {
            id: mountainBackdrop
            objectName: "lockWallpaperImage"
            readonly property real aspect: implicitHeight > 0 ? implicitWidth / implicitHeight : 0.75
            height: parent.height
            width: Math.max(parent.width, height * aspect)
            x: Math.max(parent.width - width, Math.min(0, parent.width / 2 - width * wallpaperImage.focusX))
            source: wallpaperImage.source
            sourceSize.height: root.customWallpaper ? 2280 : 0
            asynchronous: root.customWallpaper
            fillMode: Image.PreserveAspectCrop
            smooth: true; mipmap: true
        }
        Rectangle { anchors.fill: parent; color: "#0a1240"; opacity: root.customWallpaper ? 0.18 : 0.38 }
        Rectangle { anchors.fill: parent; color: "#493860"; opacity: root.lockWallpaper === "twilight" ? 0.32 : 0 }
        ShaderEffectSource {
            id: clockBackdropSource
            sourceItem: mountainBackdrop
            live: true
            visible: false
        }
        Item {
            id: clockMask
            anchors.fill: parent
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 163; width: 162; height: 170
                opacity: lockHoursIn.value
                transform: Translate { x: lockHoursIn.dx * lockHoursIn.pull; y: lockHoursIn.dy * lockHoursIn.pull + lockPage.clockLag }
                text: root.hourText; color: "white"
                font.family: lockFont.name; font.pixelSize: 190; font.weight: Font.ExtraLight
                font.letterSpacing: -3; renderType: Text.QtRendering
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 332; width: 162; height: 170
                opacity: lockMinutesIn.value
                transform: Translate { x: lockMinutesIn.dx * lockMinutesIn.pull; y: lockMinutesIn.dy * lockMinutesIn.pull + lockPage.clockLag }
                text: root.minuteText; color: "white"
                font.family: lockFont.name; font.pixelSize: 190; font.weight: Font.ExtraLight
                font.letterSpacing: -3; renderType: Text.QtRendering
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }
        ShaderEffectSource {
            id: clockMaskSource
            sourceItem: clockMask
            hideSource: true
            live: true
            visible: false
        }
        MultiEffect {
            objectName: "clockBackdropBlur"
            anchors.fill: parent
            source: clockBackdropSource
            maskEnabled: true
            maskSource: clockMaskSource
            blurEnabled: true
            blur: 0.65
            blurMax: 32
            autoPaddingEnabled: false
        }
        Copy {
            id: lockDateText
            objectName: "lockDate"
            y: 143; width: parent.width; horizontalAlignment: Text.AlignHCenter
            opacity: lockDateIn.value
            transform: Translate { x: lockDateIn.dx * lockDateIn.pull; y: lockDateIn.dy * lockDateIn.pull + lockPage.clockLag }
            text: Qt.formatDate(root.now, "MMM dd  ddd")
            font.pixelSize: 13; font.weight: Font.Normal; color: "#e5eef5"
        }
        Text {
            id: lockHoursText
            objectName: "lockHours"
            opacity: 0.4 * lockHoursIn.value
            transform: Translate { x: lockHoursIn.dx * lockHoursIn.pull; y: lockHoursIn.dy * lockHoursIn.pull + lockPage.clockLag }
            anchors.horizontalCenter: parent.horizontalCenter; y: 163; width: 162; height: 170
            text: root.hourText; color: root.lockMinuteColor
            font.family: lockFont.name; font.pixelSize: 190; font.weight: Font.ExtraLight
            font.letterSpacing: -3
            renderType: Text.QtRendering
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            Accessible.name: "Current time " + root.timeText
        }
        Text {
            id: lockMinutesText
            objectName: "lockMinutes"
            opacity: 0.4 * lockMinutesIn.value * (1 - fanSpring.value)
            transform: Translate { x: lockMinutesIn.dx * lockMinutesIn.pull; y: lockMinutesIn.dy * lockMinutesIn.pull + lockPage.clockLag }
            anchors.horizontalCenter: parent.horizontalCenter; y: 332; width: 162; height: 170
            text: root.minuteText; color: root.lockMinuteColor
            font.family: lockFont.name; font.pixelSize: 190; font.weight: Font.ExtraLight
            font.letterSpacing: -3
            renderType: Text.QtRendering
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            Accessible.ignored: true
        }
        Action {
            id: customizeButton
            objectName: "customizeLockButton"
            x: (parent.width - width) / 2; y: 673; width: 126; height: 48
            text: "Customize"
            onClicked: appearance.open()
            background: Rectangle {
                radius: 24; color: customizeButton.down ? "#44698098" : "transparent"
                border.width: customizeButton.activeFocus ? 2 : 1
                border.color: customizeButton.activeFocus ? "#ffffff" : "#33ffffff"
                Frost { anchors.fill: parent; z: -1; radius: parent.radius; backdrop: mountainBackdrop; tint: "#263e5971" }
            }
            contentItem: Text { text: customizeButton.text; color: "#eff6fb"; font.family: root.typeface; font.pixelSize: root.largeText ? 16 : 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        }
        // Notifications: a collapsed stack under the clock; tap to fan it out
        // (the minutes fade), swipe a card sideways to dismiss, tap to open.
        Spring { id: fanSpring; precision: 0.001 }
        Connections { target: root; function onNotesExpandedChanged() { fanSpring.go(root.notesExpanded ? 1 : 0, null, 0.42, 0.74) } }
        Item {
            id: noteStack
            objectName: "notificationStack"
            x: 16; width: parent.width - 32; y: 0; height: parent.height
            readonly property int count: root.notifications.length
            Repeater {
                model: root.notifications
                delegate: Item {
                    id: note
                    required property var modelData
                    required property int index
                    objectName: "notification_" + modelData.key
                    readonly property int depth: index           // 0 = front (newest)
                    readonly property real fan: fanSpring.value
                    // Stacked: front card at 528, the next two peek below it.
                    readonly property real stackY: 528 + Math.min(depth, 2) * 8
                    readonly property real listY: 528 - depth * 72
                    width: noteStack.width; height: 64
                    y: stackY + (listY - stackY) * fan + arrive.value
                    z: 10 - depth
                    scale: (1 - Math.min(depth, 2) * 0.05) * (1 - fan) + fan
                    opacity: (depth < 3 ? 1 : 0) * (1 - fan) + fan * (depth < 6 ? 1 : 0)
                    visible: opacity > 0.01 && root.lockOpacity > 0
                    transform: Translate { x: swipeX.value }
                    Spring { id: swipeX; precision: 0.3; onRested: if (Math.abs(target) > 1) root.dismissNotification(note.modelData.key) }
                    Spring { id: arrive; precision: 0.2 }
                    Component.onCompleted: { arrive.jump(30); arrive.go(0, null, 0.45, 0.72) }
                    Rectangle {
                        anchors.fill: parent; radius: 20
                        color: "#a6141a24"; border.width: 1; border.color: "#1fffffff"
                        Frost { anchors.fill: parent; z: -1; radius: parent.radius; backdrop: mountainBackdrop; tint: "#33141a24" }
                    }
                    AppIcon { x: 12; y: 12; size: 40; app: note.modelData.app }
                    Text { x: 64; y: 12; text: note.modelData.title; color: "#ffffff"; font.family: root.typeface; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { anchors.right: parent.right; anchors.rightMargin: 14; y: 13; text: note.modelData.time; color: "#99ffffff"; font.family: root.typeface; font.pixelSize: 11 }
                    Text { x: 64; y: 33; width: parent.width - 78; text: note.modelData.body; color: "#d9ffffff"; elide: Text.ElideRight; font.family: root.typeface; font.pixelSize: 13 }
                    Text {
                        visible: note.depth === 0 && noteStack.count > 1 && note.fan < 0.5
                        anchors.right: parent.right; anchors.rightMargin: 14; y: 33
                        text: "+" + (noteStack.count - 1); color: "#99ffffff"; font.family: root.typeface; font.pixelSize: 11
                    }
                    DragHandler {
                        id: noteDrag
                        target: null; yAxis.enabled: false
                        enabled: note.depth === 0 || root.notesExpanded
                        onTranslationChanged: if (active) swipeX.jump(translation.x)
                        onActiveChanged: {
                            if (active) return
                            const v = centroid.velocity.x
                            if (Math.abs(translation.x + v * 0.2) > note.width * 0.4)
                                swipeX.go(Math.sign(translation.x + v * 0.2) * (note.width + 40), v, 0.3, 1)
                            else swipeX.go(0, v, 0.32, 0.7)
                        }
                    }
                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        enabled: note.depth === 0 || root.notesExpanded
                        onTapped: (!root.notesExpanded && noteStack.count > 1) ? root.notesExpanded = true : root.openNotification(note.modelData)
                    }
                }
            }
            Action {
                objectName: "clearNotifications"
                visible: fanSpring.value > 0.05 && noteStack.count > 0
                opacity: fanSpring.value
                x: noteStack.width - width; y: 528 - noteStack.count * 72 + 16; width: 104; height: 36
                text: "Clear all"; compact: true; subtle: true
                onClicked: { root.notifications = []; root.notesExpanded = false }
            }
        }
        Action {
            id: enterButton
            objectName: "unlockButton"
            x: 70; y: 611; width: parent.width - 140; height: 48
            text: "Swipe up to open"
            opacity: 1 - root.unlockPeek * 2
            Accessible.name: "Open demo shell"
            Accessible.description: "Activate or swipe up to enter the demo; no authentication"
            onClicked: root.commitUnlock(0)
            background: Rectangle { radius: 24; color: enterButton.down ? "#40587890" : "transparent"; border.width: enterButton.activeFocus ? 2 : 0; border.color: "white" }
            contentItem: Text {
                text: enterButton.text; color: "#bacbda"
                transform: Translate { id: hintDrift; y: hintSpring.value }
                // Slow, quiet nudge upward: a velocity kick on a soft spring.
                Spring { id: hintSpring; precision: 0.05 }
                MotionPulse {
                    property real elapsed: 0
                    active: root.locked && !root.reducedMotion && !appearance.visible && root.lockDrag === 0
                    onFrame: seconds => { elapsed += seconds; if (elapsed >= 2.8) { elapsed %= 2.8; hintSpring.go(0, -60, 0.7, 0.45) } }
                    onActiveChanged: if (!active) { elapsed = 0; hintSpring.jump(0) }
                } font.family: root.typeface; font.pixelSize: root.largeText ? 15 : 11; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
        }
        // Flashlight shortcut (bottom left, as on iOS). Demo state only.
        GlassSurface {
            objectName: "lockFlashlight"
            x: 30; y: 676; width: 50; height: 50; radius: 25
            tint: root.flashDemo ? "#ffffff" : "#59000000"
            backdrop: mountainBackdrop
            scale: flashScale.value
            MotionFollow { id: flashScale; destination: flashTap.pressed ? 1.15 : 1; reducedMotion: root.reducedMotion; response: 0.24; damping: 0.85 }
            opacity: 1 - root.unlockPeek * 2
            SignalIcon { anchors.centerIn: parent; width: 22; height: 22; symbol: "flash"; ink: root.flashDemo ? "#1c1c1e" : "#ffffff" }
            TapHandler { id: flashTap; onTapped: root.flashDemo = !root.flashDemo }
            Accessible.role: Accessible.Button; Accessible.name: "Flashlight, demo " + (root.flashDemo ? "on" : "off")
        }
        Copy { y: 736; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "okemOS · demo"; font.pixelSize: 9; color: "#9db2c3" }
        Spring {
            id: popSpring; precision: 0.002
            onValueChanged: { appearance.opacity = Math.max(0, Math.min(1, value)); appearance.scale = 0.88 + 0.12 * value }
            onRested: if (target === 0) appearance.visible = false
        }
        Popup {
            id: appearance
            objectName: "lockAppearancePanel"
            x: 20; y: 282; width: lockPage.width - 40
            padding: 20; modal: true; focus: true
            // Spring-driven: pops in with a slight overshoot, retargets if
            // closed mid-flight.
            enter: Transition {}
            exit: Transition {}
            closePolicy: Popup.NoAutoClose
            readonly property bool motionOpened: visible && popSpring.target === 1 && !popSpring.running
            function open() {
                if (!visible) { popSpring.jump(0); opacity = 0; scale = 0.88 }
                visible = true
                popSpring.go(1, null, 0.38, 0.72)
            }
            function close() { popSpring.go(0, null, 0.22, 1) }
            Shortcut { sequence: "Escape"; enabled: appearance.visible; onActivated: appearance.close() }
            onClosed: if (root.locked) customizeButton.forceActiveFocus()
            background: Rectangle { radius: 26; color: "#f2f5f8" }
            contentItem: Column {
                spacing: 12
                Copy { text: "Lock appearance"; font.pixelSize: 24; font.weight: Font.Medium }
                Copy { width: parent.width; text: "Preview only · saved for this session"; color: root.muted; font.pixelSize: 13 }
                Copy { text: "Clock color: " + (root.lockClockColor.toString() === "#b9e0f3" ? "Ice blue" : "White"); font.pixelSize: 13 }
                RowLayout {
                    width: parent.width; spacing: 8
                    Action { objectName: "lockBlueButton"; text: "Ice blue"; Layout.fillWidth: true; checkable: true; checked: root.lockClockColor.toString() === "#b9e0f3"; onClicked: root.lockClockColor = "#b9e0f3" }
                    Action { objectName: "lockWhiteButton"; text: "White"; Layout.fillWidth: true; checkable: true; checked: root.lockClockColor.toString() !== "#b9e0f3"; onClicked: root.lockClockColor = "#ffffff" }
                }
                Copy { text: "Mountain light: " + (root.lockWallpaper === "mist" ? "Mist blue" : "Twilight"); font.pixelSize: 13 }
                RowLayout {
                    width: parent.width; spacing: 8
                    Action { objectName: "lockMistButton"; text: "Mist blue"; Layout.fillWidth: true; onClicked: root.lockWallpaper = "mist" }
                    Action { objectName: "lockTwilightButton"; text: "Twilight"; Layout.fillWidth: true; onClicked: root.lockWallpaper = "twilight" }
                }
                Action { objectName: "lockAppearanceDoneButton"; width: parent.width; text: "Return to lock"; primary: true; onClicked: appearance.close() }
            }
        }
    }

    Item {
        id: homePage
        objectName: "homePage"
        visible: homeMotion.active || root.unlockPeek > 0 || root.recentsActive
        // Search/App Library own touch input for their entire lifetime,
        // including dismissal; the receding Home is visual only.
        enabled: homeMotion.selected && root.launcherMode === "" && !root.recentsActive
        opacity: root.recentsActive || (root.page === "home" && root.sessionDepth > 0) ? 1 : root.homeOpacity
        transform: homeMotion.transforms
        PageMotion { id: homeMotion; objectName: "homeMotion"; name: "home"; host: homePage; effectiveZoom: root.homeZoom; zoomOrigin: root.homeOrigin }
        // Full screen so the control-center blur layer covers all of home.
        anchors.fill: parent
        // While paging, neither page may show outside the screen.
        clip: pagerSpring.value < 0.999
        layer.enabled: root.blurWarm || root.recentsActive
        layer.effect: BackdropBlur { blur: Math.max(root.quickBlur, root.recentsProgress * 0.65) }
        Arrival { id: homeDockIn; item: homeDock; page: "home"; pinned: root.dockReturning }
        // Today View darkens the wallpaper as it slides in.
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.35 * (1 - pagerSpring.value) }
        // ---- Today View (page left of home) ----
        Item {
            id: todayContent
            objectName: "todayView"
            x: 16 - root.width + root.pagerShift; y: 52; width: parent.width - 32; height: 690
            visible: pagerSpring.value < 0.999
            Rectangle {
                objectName: "todaySearch"
                width: parent.width; height: 40; radius: 12; color: "transparent"
                Frost { anchors.fill: parent; radius: parent.radius; tint: "#30ffffff"; z: -1 }
                Row { x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                      SignalIcon { symbol: "search"; width: 16; height: 16; ink: "#ccffffff"; anchors.verticalCenter: parent.verticalCenter }
                      Copy { text: "Search"; color: "#ccffffff"; font.pixelSize: 15 } }
                TapHandler { onTapped: root.openLauncher("search", 0) }
            }
            Copy { y: 54; text: Qt.formatDate(root.now, "dddd d MMMM"); color: "#ffffff"; font.pixelSize: 22; font.weight: Font.DemiBold }
            Flow {
                y: 96; width: parent.width; spacing: 12
                Repeater {
                    model: [["upnext", 1], ["notes", 1], ["weather", 0.5], ["timer", 0.5]]
                    delegate: Item {
                        id: todayCell
                        required property var modelData
                        required property int index
                        // Two half-width widgets share the last row.
                        width: todayContent.width * modelData[1] - (modelData[1] < 1 ? 6 : 0)
                        height: 150
                        HomeWidget {
                            id: todayWidget
                            objectName: "todayWidget_" + todayCell.modelData[0]
                            width: parent.width; height: 150
                            kind: todayCell.modelData[0]
                            now: root.now; typeface: root.typeface; note: root.note; events: root.calendarEvents
                            temp: weatherView.temp; cond: weatherView.cond; condName: weatherView.conditionName(weatherView.cond)
                            high: weatherView.high; low: weatherView.low; hourly: weatherView.hourly
                            notesSurface: root.backgroundColor; notesInk: root.foreground; notesAccent: root.accent
                            timerRunning: clockView.timerActive; timerText: clockView.fmtTimer(clockView.timerRemaining)
                            timerFraction: clockView.timerTotal > 0 ? 1 - clockView.timerRemaining / clockView.timerTotal : 0
                            pressed: todayTap.pressed
                            scale: todayPress.value
                            PressMotion { id: todayPress; down: todayWidget.pressed; depth: 0.95 }
                            TapHandler { id: todayTap; onTapped: root.launchFrom(root.widgetApp[todayWidget.kind], todayWidget) }
                        }
                    }
                }
            }
        }
        Item {
        id: homeContent
        // iOS-style springboard: a 4-column grid of labelled icons and 2x2 /
        // 4x2 widgets (first-fit from root.homeOrder) above a full-width dock.
        x: 22 + root.pagerShift; y: 52; width: parent.width - 44; height: 690
        opacity: 1 - 0.9 * Math.min(1, root.launcherReveal)
        scale: 1 - 0.06 * Math.min(1, root.launcherReveal)
        readonly property real cellW: width / 4
        // Square cells (no labels): a small widget is a square, a medium one
        // the same height and twice as wide.
        readonly property real cellH: cellW
        // Top-left of grid cell (column, row), for a 76x76 tile.
        function cellX(c) { return c * cellW + (cellW - 76) / 2 }
        function cellY(r) { return r * cellH + (cellH - 76) / 2 }
        // Tap on empty home while editing: done.
        TapHandler {
            enabled: root.homeEditing && !gallery.visible
            onTapped: (point) => {
                const p = homeContent.mapToItem(editControls, point.position.x, point.position.y)
                if (!editControls.contains(p)) root.homeEditing = false
            }
        }
        Repeater {
            model: root.homeWidgets
            delegate: Item {
                id: widgetCell
                required property string modelData
                readonly property string kind: modelData.slice(2)
                readonly property var slot: root.homeLayout[modelData] || { c: 0, r: 0, w: 2, h: 2 }
                objectName: "homeWidget_" + kind
                x: widgetX.value
                y: widgetY.value
                MotionFollow { id: widgetX; destination: widgetCell.slot.c * homeContent.cellW + 4 + widgetDrag.activeTranslation.x; animated: !widgetDrag.active && root.homeEditing; reducedMotion: root.reducedMotion; response: 0.32; damping: 0.85 }
                MotionFollow { id: widgetY; destination: widgetCell.slot.r * homeContent.cellH + 4 + widgetDrag.activeTranslation.y; animated: !widgetDrag.active && root.homeEditing; reducedMotion: root.reducedMotion; response: 0.32; damping: 0.85 }
                width: slot.w * homeContent.cellW - 8; height: slot.h * homeContent.cellH - 8
                z: widgetDrag.active ? 5 : 0
                rotation: root.homeEditing && !widgetDrag.active ? 1.0 * Math.sin(root.wiggleT * 19 + kind.length) : 0
                opacity: widgetIn.value
                Arrival { id: widgetIn; page: "home"; pinned: !root.reducedMotion && root.returnItem(root.widgetApp[widgetCell.kind]) === widgetCell && root.motionFor(root.widgetApp[widgetCell.kind]).fromIcon }
                scale: widgetPress.value
                PressMotion { id: widgetPress; down: widgetTap.pressed && !root.homeEditing; depth: 0.95 }
                transform: Translate { x: widgetIn.dx * widgetIn.pull; y: widgetIn.dy * widgetIn.pull }
                HomeWidget {
                    id: homeWidgetFace
                    objectName: "homeWidgetFace_" + widgetCell.kind
                    anchors.fill: parent
                    kind: widgetCell.kind
                    now: root.now; typeface: root.typeface; note: root.note; events: root.calendarEvents
                    temp: weatherView.temp; cond: weatherView.cond; condName: weatherView.conditionName(weatherView.cond)
                    high: weatherView.high; low: weatherView.low; hourly: weatherView.hourly
                    notesSurface: root.backgroundColor; notesInk: root.foreground; notesAccent: root.accent
                    timerRunning: clockView.timerActive; timerText: clockView.fmtTimer(clockView.timerRemaining)
                    timerFraction: clockView.timerTotal > 0 ? 1 - clockView.timerRemaining / clockView.timerTotal : 0
                    pressed: widgetTap.pressed && !root.homeEditing
                }
                TapHandler {
                    id: widgetTap
                    onTapped: if (!root.homeEditing) root.launchFrom(root.widgetApp[widgetCell.kind], widgetCell)
                    onLongPressed: if (!root.homeEditing) root.showQuickActions(root.widgetApp[widgetCell.kind], widgetCell.kind, widgetCell)
                }
                DragHandler {
                    id: widgetDrag
                    target: null
                    enabled: root.homeEditing
                    onActiveChanged: if (!active) root.dropHomeItem(widgetCell.modelData, Qt.point(widgetCell.x + 40, widgetCell.y + 40))
                }
                Rectangle {
                    objectName: "removeWidget_" + widgetCell.kind
                    visible: root.homeEditing
                    x: -8; y: -8; width: 22; height: 22; radius: 11; color: "#e6d1d1d6"
                    Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "#1c1c1e" }
                    TapHandler { margin: 10; onTapped: root.removeHomeItem(widgetCell.modelData) }
                }
            }
        }
        AppTile { id: clockTile; objectName: "clockApp"; text: "Clock"; destination: "clock"; staggerPage: "home" }
        AppTile { id: calendarTile; objectName: "calendarApp"; text: "Calendar"; destination: "calendar"; staggerPage: "home" }
        AppTile { id: weatherTile; objectName: "weatherApp"; text: "Weather"; destination: "weather"; staggerPage: "home" }
        AppTile { id: aboutTile; objectName: "aboutApp"; text: "About"; destination: "about"; staggerPage: "home" }
        // Search pill above the dock (same as swiping down on home); page
        // dots show while the pager moves.
        Rectangle {
            id: homeSearchPill
            objectName: "homeSearchPill"
            enabled: !root.homeEditing
            anchors.horizontalCenter: parent.horizontalCenter
            y: homeDock.y - 40; width: 92; height: 28; radius: 14
            color: "transparent"
            opacity: 0 // Geometry anchor only; the persistent search field owns its visual.
            Frost { anchors.fill: parent; radius: parent.radius; tint: "#30ffffff"; z: -1 }
            Row {
                anchors.centerIn: parent; spacing: 5
                SignalIcon { symbol: "search"; width: 12; height: 12; ink: "#ffffff"; anchors.verticalCenter: parent.verticalCenter }
                Copy { text: "Search"; color: "#ffffff"; font.pixelSize: 12; font.weight: Font.Medium }
            }
            TapHandler { margin: 8; onTapped: root.openLauncher("search", 0) } // 44-high target
        }
        Row {
            objectName: "pageDots"
            anchors.horizontalCenter: parent.horizontalCenter; y: homeDock.y - 28; spacing: 8
            opacity: root.homeEditing ? 0 : pagerSpring.running ? 1 : 0
            Repeater { model: 2
                Rectangle { required property int index; width: 7; height: 7; radius: 3.5
                            color: Qt.rgba(1, 1, 1, Math.abs(index - pagerSpring.value) < 0.5 ? 1 : 0.4) } }
        }
        // Bottom app row: no decorative backdrop.
        Item {
            id: homeDock
            objectName: "homeDock"
            y: parent.height - height; x: -8
            width: parent.width + 16; height: 84
            opacity: homeDockIn.pinned ? 1 : homeDockIn.value
            Row {
                id: dockRow
                anchors.centerIn: parent; spacing: 24
                AppTile { id: settingsTile; objectName: "settingsApp"; dock: true; text: "Settings"; destination: "settings"; staggerPage: "home" }
                AppTile { id: notesTile; objectName: "notesApp"; dock: true; text: "Notes"; destination: "notes"; staggerPage: "home" }
                AppTile { id: terminalTile; objectName: "terminalApp"; dock: true; text: "Terminal"; destination: "terminal"; staggerPage: "home" }
            }
        }
        }
        // Jiggle-mode controls: "+" widget gallery and Done.
        Row {
            id: editControls
            objectName: "editControls"
            visible: root.homeEditing
            anchors.horizontalCenter: parent.horizontalCenter; y: homeContent.y + homeDock.y - 42; spacing: 10
            Repeater {
                model: [["+", "editAdd"], ["Done", "editDone"]]
                delegate: Rectangle {
                    id: editPill
                    required property var modelData
                    objectName: modelData[1]
                    width: modelData[0] === "+" ? 34 : 64; height: 30; radius: 15; color: "transparent"
                    Frost { anchors.fill: parent; radius: parent.radius; tint: "#55ffffff"; z: -1 }
                    Copy { anchors.centerIn: parent; text: editPill.modelData[0]; color: "#ffffff"; font.pixelSize: editPill.modelData[0] === "+" ? 20 : 14; font.weight: Font.DemiBold }
                    TapHandler { margin: 7; onTapped: if (editPill.modelData[1] === "editDone") root.homeEditing = false; else galleryIn.go(1, null, 0.42, 0.84) }
                }
            }
        }
    }

    // Widget gallery (jiggle mode "+"): widgets not on home, tap to add.
    Spring { id: galleryIn; precision: 0.001 }
    Item {
        id: gallery
        objectName: "widgetGallery"
        anchors.fill: parent
        z: 2.7
        visible: galleryIn.value > 0.002
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.4 * galleryIn.value
                    TapHandler { onTapped: galleryIn.go(0, null, 0.3, 1) } }
        GlassSurface {
            objectName: "gallerySurface"
            width: parent.width; height: 470; radius: 28; tint: "#e61c1c1e"
            y: parent.height - height * galleryIn.value + 28
            Copy { x: 20; y: 18; text: "Add Widget"; color: "#ffffff"; font.pixelSize: 20; font.weight: Font.Bold }
            Copy { anchors.right: parent.right; anchors.rightMargin: 20; y: 20; text: "Close"; color: "#0a84ff"; font.pixelSize: 16
                   TapHandler { margin: 10; onTapped: galleryIn.go(0, null, 0.3, 1) } }
            Flickable {
                x: 16; y: 60; width: parent.width - 32; height: 390; clip: true
                contentHeight: galleryGrid.height
                Flow {
                    id: galleryGrid
                    width: parent.width; spacing: 12
                    Repeater {
                        model: Object.keys(root.widgetSpans).filter(k => root.homeOrder.indexOf("w:" + k) < 0)
                        delegate: Column {
                            id: galleryItem
                            required property string modelData
                            objectName: "galleryAdd_" + modelData
                            spacing: 6
                            readonly property bool wide: root.widgetSpans[modelData][0] === 4
                            HomeWidget {
                                width: galleryItem.wide ? galleryGrid.width : (galleryGrid.width - 12) / 2; height: 140
                                kind: galleryItem.modelData
                                now: root.now; typeface: root.typeface; note: root.note; events: root.calendarEvents
                                temp: weatherView.temp; cond: weatherView.cond; condName: weatherView.conditionName(weatherView.cond)
                                high: weatherView.high; low: weatherView.low; hourly: weatherView.hourly
                                notesSurface: root.backgroundColor; notesInk: root.foreground; notesAccent: root.accent
                                pressed: galleryTap.pressed
                                TapHandler { id: galleryTap; onTapped: { root.addHomeItem("w:" + galleryItem.modelData, true); galleryIn.go(0, null, 0.3, 1) } }
                            }
                            Copy { anchors.horizontalCenter: parent.horizontalCenter; text: root.widgetTitles[galleryItem.modelData]; color: "#ffffff"; font.pixelSize: 13 }
                        }
                    }
                }
            }
            Copy { visible: galleryGrid.children.length <= 1; x: 20; y: 80; text: "All widgets are on your Home Screen."; color: "#8e8e93" }
        }
    }

    // Long-press menu: blurred-dark backdrop, the lifted icon and its actions.
    Item {
        id: quickActions
        objectName: "quickActions"
        anchors.fill: parent
        z: 2.8
        visible: (root.qaApp !== "" || root.qaWidget !== "") && qaSpring.value > 0.002
        readonly property real v: Math.max(0, qaSpring.value)
        readonly property var actions: root.quickActionsFor(root.qaApp, root.qaWidget)
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.45 * Math.min(1, quickActions.v)
                    TapHandler { onTapped: root.hideQuickActions() } }
        AppIcon {
            visible: root.qaWidget === ""
            app: root.qaApp
            x: root.qaRect.x + (root.qaRect.width - width) / 2; y: root.qaRect.y + 8
            scale: 1 + 0.08 * quickActions.v
        }
        GlassSurface {
            id: qaMenu
            objectName: "quickMenu"
            readonly property bool below: root.qaRect.y + root.qaRect.height + height + 20 < root.height
            width: 236; height: qaColumn.height; radius: 14; tint: "#d9f2f2f7"
            clip: true
            x: Math.max(12, Math.min(root.width - width - 12, root.qaRect.x + root.qaRect.width / 2 - width / 2))
            y: below ? root.qaRect.y + (root.qaWidget === "" ? 72 : root.qaRect.height + 8) : root.qaRect.y - height - 8
            transformOrigin: below ? Item.Top : Item.Bottom
            scale: 0.5 + 0.5 * quickActions.v
            opacity: Math.min(1, quickActions.v * 1.5)
            Column {
                id: qaColumn
                width: parent.width
                Repeater {
                    model: quickActions.actions
                    delegate: Rectangle {
                        id: qaRow
                        required property var modelData
                        required property int index
                        objectName: "qa_" + modelData.id
                        width: qaColumn.width; height: 46
                        color: qaTap.pressed ? "#26000000" : "transparent"
                        Rectangle { visible: qaRow.index > 0; width: parent.width; height: 1; color: "#1f000000" }
                        Copy { x: 16; anchors.verticalCenter: parent.verticalCenter; text: qaRow.modelData.title; color: qaRow.modelData.danger ? "#ff3b30" : "#1c1c1e"; font.pixelSize: 15 }
                        SignalIcon { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18
                                     symbol: qaRow.modelData.symbol; ink: qaRow.modelData.danger ? "#ff3b30" : "#1c1c1e" }
                        TapHandler { id: qaTap; onTapped: root.runQuickAction(qaRow.modelData.id) }
                    }
                }
            }
        }
    }

    // ---- Home launcher: swipe down for search, swipe up for the app drawer ----
    // One overlay with two modes. The finger drives `launcherSpring` directly
    // (rubber-banding past full), and release projects the flick ~0.2 s ahead
    // to decide, then the same spring carries on with the finger's speed.
    property string launcherMode: ""
    readonly property real launcherSpan: launcherMode === "drawer" ? 420 : 220
    readonly property real launcherReveal: Math.max(0, launcherSpring.value)
    property string launcherQuery: ""
    Spring {
        id: launcherSpring
        precision: 0.001
        onRested: if (target === 0) { root.launcherMode = ""; root.launcherQuery = "" }
    }
    function openLauncher(mode, velocity) {
        if (page !== "home" || locked) return
        launcherMode = mode
        // Critically damped on taps/slow drags; only fast swipes overshoot slightly.
        const v = velocity || 0
        const fast = highVelocityFactor(v * launcherSpan)
        launcherSpring.go(1, v, 0.4, 1 - 0.22 * fast)
        if (mode === "search") Qt.callLater(() => launcherField.forceActiveFocus())
    }
    function closeLauncher(velocity) {
        if (launcherMode === "") return
        root.forceActiveFocus()
        launcherSpring.go(0, velocity || 0, 0.32, 0.92)
        if (!launcherSpring.running) { launcherMode = ""; launcherQuery = "" }
    }
    function launchFromLauncher(app, item) {
        const p = item.mapToItem(root, item.width / 2, item.height / 2)
        launchTile = tileFor(app)
        entryFace = item
        openPage(app, p)
        entryFace = null
        launcherSpring.go(0, null, 0.2, 1)
    }
    // Swipe surface on home (below the dock and edges, which keep their gestures).
    Item {
        id: homeSwipeSurface
        objectName: "homeSwipeSurface"
        anchors.fill: parent
        z: -1
        property var samples: []
        property real sign: 1
        // Sideways drags page between Today View and home (decided at start).
        property bool pager: false
        property real pagerStart: 1
        DragHandler {
            id: homeSwipe
            target: null
            enabled: root.page === "home" && !root.locked && root.gesture === "" && root.searchMode === ""
                     && !root.homeEditing && (root.launcherMode === "" || active)
            onActiveChanged: {
                if (active) {
                    homeSwipeSurface.samples = []
                    const dx0 = centroid.scenePosition.x - centroid.scenePressPosition.x
                    const d = centroid.scenePosition.y - centroid.scenePressPosition.y
                    if (Math.abs(dx0) > Math.abs(d)) {
                        homeSwipeSurface.pager = true
                        homeSwipeSurface.pagerStart = pagerSpring.value
                        pagerSpring.stop()
                        return
                    }
                    homeSwipeSurface.sign = d >= 0 ? 1 : -1
                    root.launcherMode = d >= 0 ? "search" : "drawer"
                    launcherSpring.stop()
                    return
                }
                if (homeSwipeSurface.pager) {
                    homeSwipeSurface.pager = false
                    // Project the flick ~0.2 s ahead and settle on the nearer page.
                    const pv = root.releaseVelocity(homeSwipeSurface.samples) / root.width
                    const goal = pagerSpring.value - pv * 0.2 < 0.5 ? 0 : 1
                    const fast = root.highVelocityFactor(pv * root.width)
                    pagerSpring.go(goal, -pv, 0.4, 1 - 0.16 * fast)
                    return
                }
                if (root.launcherMode === "") return
                const p = launcherSpring.value * root.launcherSpan
                const v = root.releaseVelocity(homeSwipeSurface.samples)
                if (v > -250 && p + v * 0.2 > root.launcherSpan * 0.35) root.openLauncher(root.launcherMode, v / root.launcherSpan)
                else root.closeLauncher(v / root.launcherSpan)
            }
            onCentroidChanged: {
                if (active && homeSwipeSurface.pager) {
                    const dx = centroid.scenePosition.x - centroid.scenePressPosition.x
                    const x = homeSwipeSurface.pagerStart - dx / root.width
                    // Rubber-band past either page.
                    pagerSpring.jump(x < 0 ? x * 0.25 : x > 1 ? 1 + (x - 1) * 0.25 : x)
                    homeSwipeSurface.samples = homeSwipeSurface.samples.concat([{ t: Date.now(), d: dx }]).slice(-8)
                    return
                }
                if (!active || root.launcherMode === "") return
                const raw = (centroid.scenePosition.y - centroid.scenePressPosition.y) * homeSwipeSurface.sign
                const x = Math.max(0, raw) / root.launcherSpan
                launcherSpring.jump(x <= 1 ? x : 1 + (x - 1) * 0.2)
                homeSwipeSurface.samples = homeSwipeSurface.samples.concat([{ t: Date.now(), d: raw }]).slice(-8)
            }
        }
    }
    Item {
        id: launcher
        objectName: "launcher"
        anchors.fill: parent
        z: 2.5
        visible: root.launcherMode !== ""
        // Only live on home: once an app opens over it, it is just fading out.
        enabled: root.page === "home"
        readonly property real r: Math.min(1, root.launcherReveal)
        readonly property bool drawer: root.launcherMode === "drawer"
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.38 * launcher.r }
        // Tap outside the content or swipe back the way it came to close.
        MouseArea {
            objectName: "launcherInputShield"
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.closeLauncher()
            onWheel: function(wheel) { wheel.accepted = true }
        }
        DragHandler {
            target: null
            xAxis.enabled: false
            property var samples: []
            property real start: 1
            onActiveChanged: {
                if (active) { samples = []; start = launcherSpring.value; launcherSpring.stop(); return }
                if (root.launcherMode === "") return
                const v = root.releaseVelocity(samples)
                if (launcherSpring.value + v * 0.2 / root.launcherSpan < 0.65) root.closeLauncher(v / root.launcherSpan)
                else root.openLauncher(root.launcherMode, v / root.launcherSpan)
            }
            onCentroidChanged: {
                if (!active) return
                // Measured in the opening direction (down for search, up for the drawer).
                const raw = (centroid.scenePosition.y - centroid.scenePressPosition.y) * (launcher.drawer ? -1 : 1)
                const x = start + raw / root.launcherSpan
                launcherSpring.jump(x <= 1 ? Math.max(0, x) : 1 + (x - 1) * 0.2)
                samples = samples.concat([{ t: Date.now(), d: raw }]).slice(-8)
            }
        }
        // One search field, anchored above the dock on Home; it expands above
        // the keyboard for search or rides with the drawer.
        GlassSurface {
            id: launcherBar
            objectName: "launcherBar"
            parent: root
            // Only sit above apps while Search or App Library is actively open;
            // on Home stay below any launching/closing app card so it never
            // floats on top of a flying app.
            z: root.launcherMode !== "" && root.page === "home" ? 2.6 : 0.2
            readonly property real sharedProgress: Math.max(0, Math.min(1, root.launcherReveal))
            readonly property real launcherBounce: Math.max(0, root.launcherReveal - 1)
            // Use reactive layout coordinates, not mapToItem(): ancestor layout
            // changes do not invalidate that function's property binding.
            // Follow homeContent's horizontal pagerShift so the Home search pill
            // slides off screen when paging to Today View (which has its own bar).
            readonly property point homePosition: Qt.point(homeContent.x + (homeContent.width - 92) / 2,
                                                            homeContent.y + homeDock.y - 40)
            visible: !root.locked && !root.homeEditing
                     && (root.launcherMode !== "" || (homeMotion.active && pagerSpring.value > 0.001))
            x: launcher.drawer ? 16 : homePosition.x + (16 - homePosition.x) * sharedProgress
            width: launcher.drawer ? root.width - 32 : 92 + (root.width - 124) * sharedProgress
            height: launcher.drawer ? 46 : 28 + 18 * sharedProgress
            radius: height / 2
            y: launcher.drawer ? drawerSheet.y + 18 : homePosition.y + (root.height - 300 - homePosition.y) * sharedProgress - launcherBounce * 26
            // The Home pill and expanded field are one persistent surface.
            // Mode changes must never reset its alpha: only geometry morphs.
            // Fade with Home/app coverage, not Search's open/close progress.
            opacity: root.page === "home"
                     ? Math.max(0, Math.min(1, root.homeOpacity * (pagerSpring.value + (1 - pagerSpring.value) * sharedProgress)))
                     : Math.max(0, Math.min(1, Math.max(root.launcherMode !== "" ? root.launcherReveal * 2 : 0,
                                                       root.homeOpacity * pagerSpring.value * (1 - root.appWallpaperBlur))))
            tint: "#33ffffff"
            border.width: 0
            TapHandler { enabled: root.launcherMode === ""; onTapped: root.openLauncher("search") }
            SignalIcon { x: 10 + 4 * launcherBar.sharedProgress; anchors.verticalCenter: parent.verticalCenter; width: 12 + 6 * launcherBar.sharedProgress; height: width; symbol: "search"; ink: "#ccffffff" }
            TextField {
                id: launcherField
                objectName: "launcherField"
                x: 28 + 12 * launcherBar.sharedProgress; width: parent.width - x - 10; height: parent.height
                background: null
                enabled: root.launcherMode !== ""
                color: "#ffffff"; placeholderText: launcherBar.sharedProgress < 0.5 ? "Search" : "Search apps and notes"; placeholderTextColor: "#ccffffff"
                font.family: root.typeface; font.pixelSize: 12 + 4 * launcherBar.sharedProgress
                text: root.launcherQuery
                onTextEdited: root.launcherQuery = text
                Keys.onEscapePressed: root.closeLauncher()
                onAccepted: { const r = root.searchResults(root.launcherQuery); if (r.length) root.launchFromLauncher(r[0].app, launcherBar) }
            }
        }
        // Search results (search mode).
        Column {
            objectName: "launcherResults"
            visible: !launcher.drawer
            x: 16; width: parent.width - 32
            y: 62 + 24 * (1 - root.launcherReveal)
            opacity: Math.max(0, (launcher.r - 0.3) / 0.7)
            spacing: 6
            Copy { text: root.launcherQuery === "" ? "Suggestions" : "Results"; color: "#b3ffffff"; font.pixelSize: 13; font.weight: Font.DemiBold; leftPadding: 4 }
            Grid {
                visible: root.launcherQuery === ""
                width: parent.width; columns: 4; spacing: 8
                Repeater {
                    model: root.appPages.slice(0, 8)
                    delegate: Item {
                        id: suggestion
                        required property string modelData
                        width: (parent.width - 24) / 4; height: 86
                        AppIcon { id: suggestionIcon; objectName: "searchSuggestionIcon_" + suggestion.modelData; app: suggestion.modelData; size: 48; anchors.horizontalCenter: parent.horizontalCenter; y: 4 }
                        Copy { anchors.horizontalCenter: parent.horizontalCenter; y: 58; text: suggestion.modelData.charAt(0).toUpperCase() + suggestion.modelData.slice(1); font.pixelSize: 11; color: "white" }
                        TapHandler { onTapped: root.launchFromLauncher(suggestion.modelData, suggestionIcon) }
                    }
                }
            }
            Repeater {
                model: root.searchResults(root.launcherQuery)
                delegate: GlassSurface {
                    id: hit
                    required property var modelData
                    objectName: "launcherHit_" + modelData.app
                    visible: root.launcherQuery !== ""
                    width: parent.width; height: visible ? 60 : 0; radius: 18
                    tint: hitTap.pressed ? "#33ffffff" : "#1fffffff"
                    AppIcon { id: hitIcon; app: hit.modelData.app; size: 40; x: 10; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 72
                        Copy { width: parent.width; text: hit.modelData.title; color: "#ffffff"; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Copy { width: parent.width; text: hit.modelData.detail; color: "#b3ffffff"; font.pixelSize: 12; elide: Text.ElideRight }
                    }
                    TapHandler { id: hitTap; onTapped: root.launchFromLauncher(hit.modelData.app, hitIcon) }
                }
            }
        }
        GlassSurface {
            id: searchKeyboard
            objectName: "searchKeyboard"
            visible: !launcher.drawer
            x: 0; width: parent.width; height: 238
            y: root.height - height + height * (1 - launcher.r) - Math.max(0, root.launcherReveal - 1) * 20
            opacity: launcher.r
            tint: "#da30343b"
            // Keys do not steal search focus; physical typing remains enabled.
            Column {
                x: 6; y: 12; width: parent.width - 12; spacing: 10
                Repeater {
                    model: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
                    delegate: Row {
                        required property string modelData
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 5
                        Repeater {
                            model: parent.modelData.split("")
                            delegate: Button {
                                required property string modelData
                                objectName: "searchKey_" + modelData
                                width: 29; height: 40; text: modelData
                                focusPolicy: Qt.NoFocus
                                background: Rectangle { radius: 6; color: parent.down ? "#89919e" : "#636a76" }
                                contentItem: Text { text: parent.text; color: "white"; font.pixelSize: 20; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                onClicked: { root.launcherQuery += modelData; launcherField.forceActiveFocus() }
                            }
                        }
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                    Button { objectName: "searchKey_backspace"; text: "⌫"; width: 62; height: 40; focusPolicy: Qt.NoFocus; onClicked: root.launcherQuery = root.launcherQuery.slice(0, -1) }
                    Button { objectName: "searchKey_space"; text: "space"; width: 160; height: 40; focusPolicy: Qt.NoFocus; onClicked: root.launcherQuery += " " }
                    Button { objectName: "searchKey_search"; text: "Search"; width: 76; height: 40; focusPolicy: Qt.NoFocus; onClicked: { const hits = root.searchResults(root.launcherQuery); if (hits.length) root.launchFromLauncher(hits[0].app, launcherBar) } }
                }
            }
        }
        // App drawer sheet (drawer mode): rises from the bottom.
        Item {
            id: drawerSheet
            objectName: "drawerSheet"
            visible: launcher.drawer
            width: parent.width; height: parent.height - 70
            y: 70 + (parent.height - 70) * 0.55 * (1 - root.launcherReveal)
            opacity: Math.min(1, root.launcherReveal * 1.6)
            Copy { objectName: "appLibraryTitle"; x: 24; y: 74; text: "App Library"; color: "#ffffff"; font.pixelSize: 15; font.weight: Font.DemiBold }
            Copy { anchors.right: parent.right; anchors.rightMargin: 24; y: 76; text: "Hold an app to add it to Home"; color: "#99ffffff"; font.pixelSize: 11 }
            Grid {
                id: drawerGrid
                x: 20; y: 104; width: parent.width - 40
                columns: 4
                readonly property real cellW: width / 4
                Repeater {
                    model: root.searchResults(root.launcherQuery).filter(h => h.detail === "App")
                    delegate: Item {
                        id: cell
                        required property var modelData
                        required property int index
                        objectName: "drawerApp_" + modelData.app
                        width: drawerGrid.cellW; height: 96
                        // Rows settle with a small stagger.
                        readonly property real lag: Math.max(0, Math.min(1, (root.launcherReveal - 0.08 * Math.floor(index / 4)) / 0.92))
                        opacity: lag
                        transform: Translate { y: 30 * (1 - cell.lag) }
                        AppIcon {
                            id: cellIcon
                            app: cell.modelData.app
                            anchors.horizontalCenter: parent.horizontalCenter; y: 6
                            dim: cellTap.pressed ? 1 : 0
                            scale: cellScale.value
                            MotionFollow { id: cellScale; destination: cellTap.pressed ? 0.9 : 1; reducedMotion: root.reducedMotion; response: 0.24; damping: 0.85 }
                        }
                        Copy { y: 66; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: cell.modelData.title; color: "#ffffff"; font.pixelSize: 12; elide: Text.ElideRight }
                        TapHandler {
                            id: cellTap
                            onTapped: root.launchFromLauncher(cell.modelData.app, cellIcon)
                            // Re-adds an app removed from the home grid.
                            onLongPressed: if (root.homeOrder.indexOf(cell.modelData.app) < 0 && ["settings", "notes", "terminal"].indexOf(cell.modelData.app) < 0) {
                                root.addHomeItem(cell.modelData.app, false); root.closeLauncher()
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: quickPage
        objectName: "quickPage"
        z: 3
        visible: quickMotion.active
        enabled: quickMotion.selected
        opacity: quickMotion.visibility
        transform: quickMotion.transforms
        PageMotion { id: quickMotion; objectName: "quickMotion"; name: "quick"; host: quickPage }
        x: 16; y: 40; width: parent.width - 32
        readonly property real gap: 12
        readonly property real cell: (width - 3 * gap) / 4
        readonly property real span2: cell * 2 + gap
        readonly property real half: span2
        // Row r drops in from above with a lag, landing with the overshoot.
        component CcRow: Item {
            id: ccRowItem
            property int row: 0
            readonly property real reveal: root.ccRow(row)
            width: parent ? parent.width : 0
            opacity: Math.max(0, Math.min(1, reveal * 1.5))
            transform: [
                Translate { y: -(30 + 18 * ccRowItem.row) * (1 - ccRowItem.reveal) },
                Scale { origin.x: ccRowItem.width / 2; xScale: 0.94 + 0.06 * ccRowItem.reveal; yScale: xScale }
            ]
        }
        function clock(t) { const s = Math.max(0, Math.round(t)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
        // Top row: edit, close, lock.
        CcRow {
            row: 0; height: 40
            DemoTile { objectName: "ccEditButton"; bare: true; glyph: 20; implicitWidth: 40; implicitHeight: 40; title: "Edit controls (demo)"; symbol: "plus"; demoToggle: false }
            DemoTile {
                objectName: "ccCloseButton"; bare: true; glyph: 22
                x: (parent.width - width) / 2; implicitWidth: 56; implicitHeight: 40
                title: "Close control center"; symbol: "chevron-down"; demoToggle: false
                onClicked: root.goBack()
            }
            DemoTile { objectName: "lockNowTile"; bare: true; glyph: 20; anchors.right: parent.right; implicitWidth: 40; implicitHeight: 40; title: "Lock"; symbol: "power"; demoToggle: false; onClicked: root.demoLock() }
        }
        // Connectivity.
        CcRow {
            row: 1; y: 52; height: quickPage.cell
            DemoTile { objectName: "airplaneTile"; width: quickPage.cell; height: quickPage.cell; title: "Airplane mode"; symbol: "airplane"; checked: root.airplaneDemo; onClicked: root.airplaneDemo = checked }
            DemoTile { objectName: "bluetoothTile"; x: quickPage.cell + quickPage.gap; width: quickPage.cell; height: quickPage.cell; title: "Bluetooth"; symbol: "bluetooth"; checked: root.bluetoothDemo; onClicked: root.bluetoothDemo = checked }
            DemoTile { objectName: "wifiTile"; wide: true; x: quickPage.span2 + quickPage.gap; width: quickPage.span2; height: quickPage.cell; title: "Wi-Fi"; subtitle: checked ? "okem-home" : "Off"; symbol: checked ? "wifi" : "wifi-off"; checked: root.wifiDemo; onClicked: root.wifiDemo = checked }
        }
        // Now playing (demo).
        CcRow {
            row: 2; y: 52 + quickPage.cell + quickPage.gap; height: quickPage.span2
            GlassSurface {
                id: mediaCard
                objectName: "mediaCard"
                width: parent.width; height: parent.height; radius: 30
                tint: "#40000000"
                Rectangle {
                    x: 16; y: 16; width: 56; height: 56; radius: 14
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#ff8a5c" }
                        GradientStop { position: 1; color: "#7a3cff" }
                    }
                    SignalIcon { anchors.centerIn: parent; width: 26; height: 26; symbol: "notes"; ink: "#ffffff" }
                }
                Column {
                    x: 86; y: 20; width: parent.width - x - 64
                    Copy { width: parent.width; text: "Night Drive"; color: "#ffffff"; font.weight: Font.DemiBold; font.pixelSize: 15; elide: Text.ElideRight }
                    Copy { width: parent.width; text: "okemOS · demo track"; color: "#b3ffffff"; font.pixelSize: 13; elide: Text.ElideRight }
                }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 16; y: 22
                    width: 40; height: 40; radius: 20; color: "#33ffffff"
                    SignalIcon { anchors.centerIn: parent; width: 20; height: 20; symbol: "headphones"; ink: "#ffffff" }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 76; spacing: 28
                    DemoTile { objectName: "skipBackTile"; bare: true; implicitWidth: 48; implicitHeight: 44; title: "Previous (demo)"; symbol: "skip-back"; demoToggle: false; onClicked: root.mediaTime = 0 }
                    DemoTile {
                        objectName: "playTile"; bare: true; glyph: 34; implicitWidth: 52; implicitHeight: 44
                        title: ""; symbol: root.playingDemo ? "pause" : "play"
                        checked: root.playingDemo; onClicked: root.playingDemo = checked
                        Accessible.name: root.playingDemo ? "Pause (demo)" : "Play (demo)"
                    }
                    DemoTile { objectName: "skipForwardTile"; bare: true; implicitWidth: 48; implicitHeight: 44; title: "Next (demo)"; symbol: "skip-forward"; demoToggle: false; onClicked: root.mediaTime = 0 }
                }
                MotionPulse {
                    active: root.playingDemo && root.page === "quick"
                    onFrame: seconds => root.mediaTime = (root.mediaTime + seconds) % root.mediaLength
                }
                Copy { x: 16; y: parent.height - 30; width: 36; text: quickPage.clock(root.mediaTime); color: "#b3ffffff"; font.pixelSize: 11 }
                Rectangle {
                    x: 56; y: parent.height - 24; width: parent.width - 112; height: 5; radius: 2.5; color: "#33ffffff"
                    Rectangle { width: parent.width * root.mediaTime / root.mediaLength; height: parent.height; radius: 2.5; color: "#ffffff" }
                }
                Copy { anchors.right: parent.right; anchors.rightMargin: 16; y: parent.height - 30; text: "-" + quickPage.clock(root.mediaLength - root.mediaTime); color: "#b3ffffff"; font.pixelSize: 11 }
            }
        }
        // Wide toggles.
        CcRow {
            row: 3; y: 52 + quickPage.cell * 3 + quickPage.gap * 3; height: quickPage.cell
            DemoTile { objectName: "quietTile"; wide: true; width: quickPage.span2; height: quickPage.cell; title: "Quiet"; symbol: "moon"; checked: root.quietDemo; onClicked: root.quietDemo = checked }
            DemoTile { objectName: "soundTile"; wide: true; x: quickPage.span2 + quickPage.gap; width: quickPage.span2; height: quickPage.cell; title: "Sound"; subtitle: checked ? "Ring" : "Silent"; symbol: checked ? "sound" : "sound-off"; checked: root.soundDemo; onClicked: root.soundDemo = checked }
        }
        // Circles flanking the two tall sliders.
        CcRow {
            row: 4; y: 52 + quickPage.cell * 4 + quickPage.gap * 4; height: quickPage.span2
            DemoTile { objectName: "dataTile"; width: quickPage.cell; height: quickPage.cell; title: "Mobile data"; symbol: "signal"; checked: root.dataDemo; onClicked: root.dataDemo = checked }
            DemoTile { objectName: "rotationTile"; y: quickPage.cell + quickPage.gap; width: quickPage.cell; height: quickPage.cell; title: "Rotation lock"; symbol: "lock"; checked: root.rotationDemo; onClicked: root.rotationDemo = checked }
            TallSlider {
                objectName: "volumeSlider"
                x: quickPage.cell + quickPage.gap; width: quickPage.cell; height: parent.height
                symbol: root.volumeDemo > 0 ? "sound" : "sound-off"
                from: 0; to: 1; value: root.volumeDemo
                onMoved: root.volumeDemo = value
                Accessible.name: "Demo volume"
            }
            TallSlider {
                id: brightnessControl
                objectName: "brightnessSlider"
                x: quickPage.span2 + quickPage.gap; width: quickPage.cell; height: parent.height
                symbol: "sun"
                from: 0; to: 1; value: root.brightnessDemo
                onMoved: root.brightnessDemo = value
                Accessible.name: "Demo brightness"
                Accessible.description: "Memory-only value; does not change display brightness"
            }
            DemoTile { objectName: "eyeTile"; x: parent.width - width; width: quickPage.cell; height: quickPage.cell; title: "Eye comfort"; symbol: "visible"; checked: root.eyeDemo; onClicked: root.eyeDemo = checked }
            DemoTile { objectName: "saverTile"; x: parent.width - width; y: quickPage.cell + quickPage.gap; width: quickPage.cell; height: quickPage.cell; title: "Battery saver"; symbol: "battery"; checked: root.saverDemo; onClicked: root.saverDemo = checked }
        }
        CcRow {
            row: 5; y: 52 + quickPage.cell * 6 + quickPage.gap * 6; height: quickPage.cell
            DemoTile { objectName: "flashTile"; wide: true; width: quickPage.span2; height: quickPage.cell; title: "Flashlight"; symbol: "flash"; checked: root.flashDemo; onClicked: root.flashDemo = checked }
            DemoTile {
                objectName: "quickSettingsButton"; wide: true
                x: quickPage.span2 + quickPage.gap; width: quickPage.span2; height: quickPage.cell
                title: "Settings"; subtitle: "Open"; symbol: "settings"; demoToggle: false
                Accessible.name: "Open Settings"
                onClicked: root.openPage("settings")
            }
        }
        CcRow {
            row: 6; y: 52 + quickPage.cell * 7 + quickPage.gap * 7; height: 20
            Copy { id: quickFoot; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Preview controls · memory-only, no hardware changes."; color: "#80ffffff"; font.pixelSize: 11 }
        }
        // Page dots on the right edge (one page for now).
        Column {
            x: parent.width + 5; y: 52 + quickPage.cell * 3; spacing: 6
            opacity: root.ccRow(3)
            Repeater { model: 2; Rectangle { required property int index; width: 5; height: 5; radius: 2.5; color: index === 0 ? "#ffffff" : "#66ffffff" } }
        }
    }

    AppCard {
        id: settingsSurface
        objectName: "settingsPage"
        name: "settings"
        Component { Item {
        ScrollView {
            id: settingsPage
            x: 24; y: 92; width: parent.width - 48; height: 572
            clip: true
            contentWidth: availableWidth
            Column {
                width: settingsPage.availableWidth; spacing: 14
                Copy { text: "Settings"; font.pixelSize: 32; font.weight: Font.Medium }
                Copy { width: parent.width; text: "Customize this shell. Preferences last for this session only."; color: root.muted; font.pixelSize: 14 }
                Copy { text: "Display & accessibility"; color: root.muted; font.pixelSize: 13 }
                Action {
                    objectName: "motionButton"
                    width: parent.width; checkable: true; checked: root.reducedMotion
                    text: "Reduced motion: " + (checked ? "on" : "off")
                    onClicked: root.reducedMotion = checked
                    Accessible.description: "Immediately settles page, panel and control motion. Off by default; session-only preference."
                }
                Action {
                    objectName: "textSizeButton"
                    width: parent.width; checkable: true; checked: root.largeText
                    text: "Larger text: " + (checked ? "on" : "off")
                    onClicked: root.largeText = checked
                }
                Copy { text: "Personalization"; color: root.muted; font.pixelSize: 13 }
                RowLayout {
                    width: parent.width; spacing: 12
                    Action { objectName: "cyanButton"; text: "Cyan"; Layout.fillWidth: true; onClicked: root.accent = "#86dfed" }
                    Action { objectName: "whiteButton"; text: "White"; Layout.fillWidth: true; onClicked: root.accent = "#f4f6f7" }
                }
                Row {
                    spacing: 8
                    Rectangle { width: 18; height: 18; radius: 9; color: root.accent; border.color: "#63778b" }
                    Copy { text: "Active color: " + (root.accent.toString() === "#86dfed" ? "Cyan" : "White"); color: root.muted; font.pixelSize: 13 }
                }
                Action { objectName: "lockButton"; width: parent.width; text: "Show demo lock screen"; symbol: "lock"; onClicked: root.demoLock() }
                Action { objectName: "settingsAboutButton"; width: parent.width; text: "About okemOS"; symbol: "info"; onClicked: root.openPage("about") }
                Copy { width: parent.width; text: "Keyboard: Tab to focus, Enter or Space to activate. Swipe up from the bottom edge for home, right from the left edge for back, down from the top for controls. The status icons (top left) open controls. Escape goes back; Alt+Home goes home; Ctrl+K opens controls; Ctrl+L shows demo lock."; color: root.muted; font.pixelSize: 13 }
            }
        }
    }

        } }
    AppCard {
        id: aboutSurface
        objectName: "aboutPage"
        name: "about"
        Component { Item {
        ScrollView {
            id: aboutPage
            x: 24; y: 92; width: parent.width - 48; height: 572
            clip: true; contentWidth: availableWidth
            Column {
                width: aboutPage.availableWidth; spacing: 24
                Copy { text: "okemOS"; font.pixelSize: 44; font.weight: Font.Medium }
                Copy { text: "Native shell prototype\nVersion 0.1.0"; color: root.muted; font.pixelSize: 16; lineHeight: 1.5 }
                Rectangle { width: parent.width; height: 1; color: "#d8e0e8" }
                Copy {
                    objectName: "wallpaperCredit"
                    width: parent.width; color: root.muted; lineHeight: 1.5
                    text: root.customWallpaper
                          ? "Home wallpaper: your own image (" + decodeURIComponent(root.wallpaperSource.toString().split("/").pop()) + "), read from disk at runtime. It is not bundled with okemOS."
                          : "Home wallpaper: Think Different, supplied by the project owner; bundled unmodified and cropped only at display time. Creator and license not provided."
                }
                Copy { width: parent.width; text: "App and system glyphs from the Adwaita icon theme (CC BY-SA 3.0 / LGPL-3.0)."; color: root.muted; lineHeight: 1.5 }
                Copy { width: parent.width; text: "Original blue-mist mountain lock screen. Stacked live time interprets a visual reference, not a pixel copy. No Xiaomi branding or proprietary assets."; color: root.muted; lineHeight: 1.5 }
                Copy { width: parent.width; text: "Built with Qt 6 + Qt Quick.\nDesigned on a 360 × 760 logical grid, scalable to 1080 × 2280."; lineHeight: 1.5 }
                Copy { width: parent.width; text: "This application is not a compositor, a secure lockscreen or a finished operating system. It runs inside a host window."; color: root.muted; lineHeight: 1.5 }
                Copy { width: parent.width; text: "No hardware controls, telemetry, networking services or persistent personal data. Time comes from the host's local clock."; color: root.muted; lineHeight: 1.5 }
                Action { width: parent.width; text: "Back to home"; symbol: "home"; onClicked: root.goHome() }
            }
        }
    }

        } }
    AppCard {
        id: notesSurface
        objectName: "notesPage"
        name: "notes"
        Component { Item {
        Column {
            id: notesPage
            x: 24; y: 92; width: parent.width - 48; spacing: 20
            Copy { text: "Notes"; font.pixelSize: 32; font.weight: Font.Medium }
            Copy { width: parent.width; text: "Editable scratchpad. Nothing is saved to disk."; color: root.muted; font.pixelSize: 14 }
            ScrollView {
                width: parent.width; height: 350; clip: true
                TextArea {
                    objectName: "noteEditor"
                    text: root.note
                    onTextChanged: root.note = text
                    wrapMode: TextEdit.Wrap
                    color: root.foreground; selectionColor: root.accent; selectedTextColor: root.backgroundColor
                    font.family: root.typeface; font.pixelSize: root.bodySize; padding: 16
                    Accessible.name: "Session scratchpad"
                    background: Rectangle { color: root.panelColor; radius: 20; border.color: parent.activeFocus ? root.blue : "#d8e0e8" }
                }
            }
        }
    }

        } }
    AppCard {
        id: clockSurface
        objectName: "clockPage"
        name: "clock"; surfaceColor: "#000000"
        Component {
        ClockView {
            objectName: "clockView"
            anchors.fill: parent
            now: root.now; typeface: root.typeface; reducedMotion: root.reducedMotion
            onTimerFinished: label => root.postBanner("clock", "Timer", label)
        }
        }
    }

    AppCard {
        id: calendarSurface
        objectName: "calendarPage"
        name: "calendar"; surfaceColor: "#ffffff"
        Component {
        CalendarView {
            objectName: "calendarView"
            anchors.fill: parent
            now: root.now; typeface: root.typeface; reducedMotion: root.reducedMotion
            events: root.calendarEvents
            onEventsEdited: e => root.calendarEvents = e
        }
        }
    }

    AppCard {
        id: weatherSurface
        objectName: "weatherPage"
        name: "weather"; surfaceColor: "#2f7fe0"
        Component {
        WeatherView {
            objectName: "weatherView"
            anchors.fill: parent
            now: root.now; typeface: root.typeface
        }
        }
    }

    AppCard {
        id: terminalSurface
        objectName: "terminalPage"
        name: "terminal"; surfaceColor: "#1d1d20"
        Component { Item {
        property alias terminalLoader: terminalLoader
        Copy {
            y: 32; width: root.width; height: 44
            text: "Terminal"; color: "#ffffff"; font.pixelSize: 15; font.weight: Font.Bold
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        // Real shell via qmltermwidget, started the first time the app opens.
        // Edge margins leave the back and home gesture strips uncovered.
        Loader {
            id: terminalLoader
            objectName: "terminalLoader"
            x: 22; y: 80; width: root.width - 44; height: root.height - 80 - 48
            active: false
            // Full pty terminal if qmltermwidget is installed, else the
            // built-in line shell (BasicTerminal + C++ ShellProcess).
            source: "TerminalView.qml"
            onStatusChanged: if (status === Loader.Error && source.toString().endsWith("TerminalView.qml")) source = "BasicTerminal.qml"
            onLoaded: if (root.page === "terminal") forceActiveFocus()
        }
        Connections {
            target: terminalLoader.item
            ignoreUnknownSignals: true
            // `exit` closes the app; the next launch starts a fresh shell.
            function onFinished() {
                Qt.callLater(() => { terminalLoader.active = false })
                if (root.page === "terminal") root.goHome()
            }
        }
        Column {
            objectName: "terminalFallback"
            x: 24; y: 120; width: root.width - 48; spacing: 14
            visible: terminalLoader.status === Loader.Error || !root.allowTerminal
            Copy { text: "Terminal unavailable"; color: "#ffffff"; font.pixelSize: 22; font.weight: Font.Medium }
            Copy {
                width: parent.width; color: "#c0c4cc"; font.pixelSize: 14
                text: root.allowTerminal ? "No terminal backend could be loaded (qmltermwidget or the built-in shell)."
                                         : "Terminal sessions are turned off for this session."
            }

        }
    }
        } }
    ClockView { id: clockWidgetModel; visible: false; now: root.now; reducedMotion: true }
    WeatherView { id: weatherWidgetModel; visible: false; now: root.now }
    readonly property Item clockView: clockSurface.contentSurface || clockWidgetModel
    readonly property Item calendarView: calendarSurface.contentSurface
    readonly property Item weatherView: weatherSurface.contentSurface || weatherWidgetModel
    readonly property Item terminalLoader: terminalSurface.contentSurface ? terminalSurface.contentSurface.terminalLoader : null
    function startTerminal() {
        if (page !== "terminal" || !allowTerminal) return
        terminalLoader.active = true
        terminalLoader.forceActiveFocus()
    }

    // Home indicator pill (visual only; the bottom gesture strip below owns input).
    Rectangle {
        id: homePill
        objectName: "homePill"
        z: 5
        visible: !root.locked && !root.recentsActive && opacity > 0.01
        opacity: (1 - root.lockOpacity) * (1 - quickMotion.visibility * 0.6) * (homeTap.pressed ? 1 : 0.85)
        x: (parent.width - width) / 2
        y: parent.height - 9 - Math.min(12, root.gesture === "home" ? root.gestureDistance * 0.05 : 0)
        width: (96 + (root.gesture === "home" ? 20 * root.gestureReveal : 0)) * (1 + 0.12 * root.searchGlow); height: 4; radius: 2
        color: root.chromeInk
    }
    // Back indicator (visual only, takes no input), ColorOS/Meizu style: a
    // translucent bulge grown out of the edge the swipe started from, centred on
    // the finger's height, with a chevron riding its crest. The bulge deepens
    // with the rubber-banded gesture distance, swells and darkens when the swipe
    // passes the commit threshold, and springs back into the edge on release.
    Item {
        id: backIndicator
        objectName: "backIndicator"
        z: 6
        width: 56; height: 240
        readonly property bool live: root.gesture === "back"
        // Rubber-banded reveal: fast at first, saturating at ~1.
        readonly property real target: live ? 1 - Math.exp(-Math.max(0, root.gestureDistance) / 70) : 0
        readonly property bool armed: live && root.gestureDistance >= root.backCommitDistance
        readonly property alias pull: pullSpring.value
        readonly property alias arm: armSpring.value
        readonly property int side: root.gestureSide
        // How far the bulge's crest stands out from the edge.
        readonly property real depth: Math.max(0, pull) * 34 + arm * 8
        onTargetChanged: {
            if (root.gesture === "back") pullSpring.jump(target)
            else pullSpring.go(0, null, 0.3, 1)
        }
        onArmedChanged: armSpring.go(armed ? 1 : 0, null, 0.32, 0.5)
        Spring { id: pullSpring; precision: 0.002 }
        Spring { id: armSpring; precision: 0.002 }
        // Flush with the starting edge; the right edge mirrors the drawing.
        x: side > 0 ? 0 : root.width - width
        y: Math.max(48 - height / 2, Math.min(root.height - 60 - height / 2, root.gestureY - height / 2))
        visible: pull > 0.002
        opacity: Math.min(1, Math.max(0, pull) * 2)
        Item {
            anchors.fill: parent
            transform: Scale { origin.x: backIndicator.width / 2; xScale: backIndicator.side < 0 ? -1 : 1 }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.rgba(0.04, 0.04, 0.06, 0.5 + 0.22 * backIndicator.arm)
                    // A smooth bell: flat into the edge at both ends, round crest.
                    startX: 0; startY: 0
                    PathCubic {
                        x: backIndicator.depth; y: backIndicator.height / 2
                        control1X: 0; control1Y: backIndicator.height * 0.28
                        control2X: backIndicator.depth; control2Y: backIndicator.height * 0.3
                    }
                    PathCubic {
                        x: 0; y: backIndicator.height
                        control1X: backIndicator.depth; control1Y: backIndicator.height * 0.7
                        control2X: 0; control2Y: backIndicator.height * 0.72
                    }
                    PathLine { x: 0; y: 0 }
                }
            }
            SignalIcon {
                width: 18; height: 18
                // Rides just inside the crest.
                x: Math.max(1, backIndicator.depth * 0.5 - width / 2 + 1)
                y: (backIndicator.height - height) / 2
                symbol: "back"; ink: "#ffffff"
                opacity: Math.max(0, Math.min(1, (backIndicator.pull - 0.25) / 0.45))
                scale: 0.75 + 0.25 * Math.max(0, backIndicator.pull) + 0.15 * backIndicator.arm
            }
        }
    }
    // Edge gestures. The strips sit *beneath* page content (z 0): pages are
    Shortcut { sequence: "Alt+Tab"; enabled: !root.locked; onActivated: root.openRecents() }
    Item {
        id: recents
        objectName: "recentsOverlay"
        anchors.fill: parent
        z: 4.5
        visible: root.recentsActive
        opacity: 1
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.22 * root.recentsProgress }
        MouseArea { anchors.fill: parent; onClicked: root.closeRecents(); onWheel: function(event) { event.accepted = true } }
        Text {
            anchors.centerIn: parent; visible: root.recentApps.length === 0
            text: "No recent apps"; color: "#e6ffffff"; font.family: root.typeface; font.pixelSize: 17
        }
        ListView {
            id: recentList
            objectName: "recentAppsList"
            x: 0; y: parent.height * 0.13
            width: parent.width; height: root.height * 0.68 + 34
            orientation: ListView.Horizontal
            layoutDirection: Qt.RightToLeft
            spacing: -root.width * 0.49
            leftMargin: (width - root.width * 0.72) / 2
            rightMargin: leftMargin
            snapMode: ListView.SnapOneItem
            boundsBehavior: Flickable.DragOverBounds
            preferredHighlightBegin: leftMargin
            preferredHighlightEnd: leftMargin + root.width * 0.72
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: 180
            model: root.recentApps
            clip: false // Dismissed cards must fly beyond the deck, not vanish at its edge.
            transform: Translate { x: deckShift.value }
            delegate: Item {
                id: task
                required property string modelData
                required property int index
                objectName: "recentTask_" + modelData
                width: root.width * 0.72; height: recentList.height
                readonly property alias previewItem: preview
                readonly property real distanceFromCenter: Math.abs(x - recentList.contentX + width / 2 - recentList.width / 2)
                z: index === recentList.currentIndex ? 1000 : 900 - Math.abs(index - recentList.currentIndex)
                scale: 1 - Math.min(0.08, distanceFromCenter / root.width * 0.12)
                transformOrigin: Item.Center
                opacity: root.recentsProgress
                Row {
                    x: 12; spacing: 7
                    AppIcon { app: task.modelData; size: 24 }
                    Text { text: task.modelData.charAt(0).toUpperCase() + task.modelData.slice(1); color: "white"; font.family: root.typeface; font.pixelSize: 13; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                }
                Rectangle {
                    id: preview
                    objectName: "recentPreview_" + task.modelData
                    y: 34 + taskLift.value; width: parent.width; height: parent.height - 34
                    radius: 28; color: root.motionFor(task.modelData).host.surfaceColor; clip: true
                    opacity: (root.taskTransitionActive && root.taskTransitionApp === task.modelData)
                             || (root.page === "home" && root.motionFor(task.modelData).fromIcon && root.motionFor(task.modelData).active) ? 0 : 1
                    property bool removing: false
                    Spring { id: taskLift; precision: 0.05; onRested: if (preview.removing) root.removeRecent(task.modelData) }
                    Image {
                        anchors.fill: parent; source: root.recentShots[task.modelData] || ""; fillMode: Image.PreserveAspectFit
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true; maskSource: recentMask
                            maskThresholdMin: 0.5; maskSpreadAtMin: 1; autoPaddingEnabled: false
                        }
                    }
                    Rectangle { id: recentMask; anchors.fill: parent; radius: 28; color: "white"; visible: false; layer.enabled: true }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Resume " + task.modelData
                    Accessible.onPressAction: root.resumeRecent(task.modelData)
                    Accessible.description: "Swipe up to remove this app from Recents"
                    TapHandler { onTapped: root.resumeRecent(task.modelData) }
                    DragHandler {
                        id: taskDrag
                        property var releaseSamples: []
                        target: null; xAxis.enabled: false; yAxis.enabled: true
                        grabPermissions: PointerHandler.CanTakeOverFromAnything
                        onActiveChanged: {
                            if (active) { releaseSamples = []; taskLift.stop(); return }
                            const velocity = root.releaseVelocity(releaseSamples)
                            if (taskLift.value < -80 || (taskLift.value < -25 && velocity < -650)) {
                                preview.removing = true
                                taskLift.go(-root.height, Math.min(-300, velocity), 0.32, 1)
                            }
                            else taskLift.go(0, velocity, 0.3, 1)
                        }
                        onTranslationChanged: if (active) {
                            taskLift.jump(Math.min(0, translation.y))
                            releaseSamples = releaseSamples.concat([{ t: Date.now(), d: taskLift.value }]).slice(-8)
                        }
                    }
                }
            }
        }
        Item {
            objectName: "recentsHome"
            width: parent.width; height: 44; anchors.bottom: parent.bottom
            Accessible.role: Accessible.Button; Accessible.name: "Home"
            Accessible.onPressAction: root.goHome()
            function clicked() { root.goHome() }
            TapHandler { onTapped: root.goHome() }
            EdgeSwipe { anchors.fill: parent; kind: "home"; sign: -1 }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 10; width: 96; height: 4; radius: 2; color: "white" }
        }
    }
    // plain items that do not accept presses, so input falls through to a strip
    // unless a real control is under the finger, which keeps taps working.
    component EdgeSwipe: Item {
        id: edge
        required property string kind
        // +1: distance grows with x/y; -1: grows against it.
        property int sign: 1
        property bool horizontal: false
        property real commitDistance: 110
        property var samples: []
        z: 0
        DragHandler {
            id: swipe
            target: null
            xAxis.enabled: edge.horizontal
            yAxis.enabled: !edge.horizontal
            enabled: root.gestureAllowed(edge.kind) || (edge.kind === "home" && root.recentsOpen) || (edge.kind === "home" && root.page === "home" && !root.recentsActive && root.launcherMode === "" && !root.homeEditing) || active
            onActiveChanged: {
                if (active) {
                    edge.samples = []
                    edge.pauseArmed = false
                    edge.peekContact = false
                    deckShift.jump(0)
                    edge.contactDx = 0
                    edge.lastMotionTime = Date.now()
                    edge.lastMotionDistance = 0
                    edge.lastMotionSpeed = 0
                    holdForRecents.stop()
                    edge.holdAnchor = Qt.point(-10000, -10000)
                    edge.startedInRecents = edge.kind === "home" && root.recentsOpen
                    if (edge.startedInRecents) {
                        edge.contactDistance = 0
                        root.systemNavigationHeld = true
                        if (root.appPages.indexOf(root.page) >= 0) {
                            edge.recentsPose = root.taskTransitionActive && root.taskTransitionApp === root.page
                                ? root.taskTransitionRect : root.taskCardBounds(root.page)
                            root.taskTransitionApp = root.page
                            if (!root.taskTransitionActive) root.taskPose(edge.recentsPose)
                            root.taskTransitionActive = true
                        }
                        return
                    }
                    edge.startedOnHome = edge.kind === "home" && root.page === "home"
                    if (edge.startedOnHome) { edge.homeTravel = 0; return }
                    if (edge.kind === "back" && root.gestureAllowed("back")) {
                        root.gestureSide = edge.sign
                        root.gestureY = root.mapFromItem(null, centroid.scenePressPosition).y
                    }
                    root.beginGesture(edge.kind); return
                }
                if (edge.startedInRecents) {
                    root.systemNavigationHeld = false
                    const v = root.releaseVelocity(edge.samples)
                    const vx = root.releaseVelocity(edge.samples, "x")
                    if (v > -250 && (edge.contactDistance + v * 0.2 > edge.commitDistance || (edge.contactDistance > 24 && v > 500)))
                        root.goHome(Math.hypot(v, vx))
                    else {
                        recentsSpring.go(1, -v / 340, 0.38, 1)
                        if (root.taskTransitionActive) root.taskMove(root.taskCardBounds(root.taskTransitionApp))
                    }
                    edge.startedInRecents = false
                    return
                }
                if (edge.peekContact) {
                    holdForRecents.stop()
                    root.systemNavigationHeld = false
                    const v = root.releaseVelocity(edge.samples)
                    const vx = root.releaseVelocity(edge.samples, "x")
                    deckShift.go(0, vx * 0.45, 0.38, 1)
                    if (Math.abs(edge.contactDx) > root.width * 0.25 && root.recentApps.length > 1) {
                        const index = Math.min(root.recentApps.length - 1, Math.max(1, Math.round(Math.abs(edge.contactDx) / (root.width * 0.6))))
                        root.resumeRecent(root.recentApps[index])
                    } else if (edge.contactDistance < 45) root.closeRecents()
                    else if (edge.contactDistance > edge.peekDistance + 100 && v > 250) root.goHome()
                    else {
                        if (root.taskTransitionActive) {
                            const landing = root.taskCardBounds(root.taskTransitionApp)
                            root.taskMove(Qt.rect(landing.x - deckShift.value, landing.y, landing.width, landing.height), {x: vx * 0.45, y: -v * 0.7})
                        }
                    }
                    edge.peekContact = false; edge.startedOnHome = false
                    return
                }
                if (edge.startedOnHome) {
                    holdForRecents.stop()
                    if (!root.recentsActive && !edge.pauseArmed && edge.homeTravel > 70) root.openLauncher("drawer")
                    edge.startedOnHome = false
                    return
                }
                if (root.gesture !== edge.kind) return
                if (edge.kind === "home" && Math.abs(root.gestureDx) > root.width * 0.25 && root.gestureDistance < 70 && root.recentApps.length > 1) {
                    root.endGesture(); root.openRecents(); root.resumeRecent(root.recentApps[1]); return
                }
                if (edge.kind === "home" && edge.pauseArmed) { root.openRecents(); return }
                const d = root.gestureDistance
                const v = root.releaseVelocity(edge.samples)
                // Physics decides: project where the release momentum would
                // carry the page (iOS-style ~0.2 s of travel). Commit if it
                // lands past the threshold; a finger moving back cancels.
                const projected = d + v * 0.2
                if (v > -250 && (projected > edge.commitDistance || (d > 24 && v > 500)))
                    root.commitGesture(v, root.releaseVelocity(edge.samples, "x"))
                else root.cancelGesture(v)
            }
            onCentroidChanged: {
                if (!active || (!edge.startedInRecents && !edge.peekContact && !edge.startedOnHome && root.gesture !== edge.kind)) return
                const now = root.mapFromItem(null, centroid.scenePosition)
                const start = root.mapFromItem(null, centroid.scenePressPosition)
                const raw = (edge.horizontal ? now.x - start.x : now.y - start.y) * edge.sign
                if (edge.startedInRecents) {
                    edge.contactDistance = Math.max(0, raw)
                    const dx = now.x - start.x
                    edge.samples = edge.samples.concat([{t: Date.now(), d: raw, x: dx}]).slice(-8)
                    recentsSpring.jump(Math.max(0, 1 - edge.contactDistance / 340))
                    if (root.taskTransitionActive) {
                        const p = edge.recentsPose
                        const scale = root.homeCardZoom(edge.contactDistance)
                        root.taskMove(Qt.rect(p.x + (p.width - p.width * scale) / 2 + dx,
                                              p.y + (p.height - p.height * scale) / 2 - edge.contactDistance,
                                              p.width * scale, p.height * scale))
                    }
                    return
                }
                if (edge.peekContact) {
                    edge.contactDistance = Math.max(0, raw)
                    const dx = now.x - start.x
                    edge.contactDx = dx
                    deckShift.jump((dx - edge.peekDx) * 0.45)
                    edge.samples = edge.samples.concat([{t: Date.now(), d: raw, x: dx}]).slice(-16)
                    if (root.taskTransitionActive) {
                        const target = root.taskCardBounds(root.taskTransitionApp)
                        const down = Math.max(0, Math.min(1, (edge.peekDistance - raw) / Math.max(1, edge.peekDistance)))
                        root.taskMove(Qt.rect(target.x * (1-down),
                                             target.y * (1-down) - Math.max(0, raw-edge.peekDistance) * 0.7,
                                             target.width + (root.width-target.width)*down,
                                             target.height + (root.height-target.height)*down))
                    }
                    return
                }
                if (edge.startedOnHome) { edge.homeTravel = Math.max(0, raw); edge.updateHold(now, edge.homeTravel); return }
                // Follows 1:1 forward; resists past the start like a rubber band.
                root.gestureDistance = raw >= 0 ? raw : raw * 0.15
                if (edge.kind === "home") edge.updateHold(now, root.gestureDistance)
                const side = edge.horizontal ? 0 : now.x - start.x
                if (edge.kind === "home") root.gestureDx = side
                if (edge.kind === "back") root.gestureY = now.y
                edge.samples = edge.samples.concat([{ t: Date.now(), d: raw, x: side }]).slice(-8)
            }
        }
        property bool pauseArmed: false
        property bool startedOnHome: false
        property bool startedInRecents: false
        property rect recentsPose: Qt.rect(0, 0, 0, 0)
        property real homeTravel: 0
        property bool peekContact: false
        property real peekDistance: 0
        property real contactDistance: 0
        property real contactDx: 0
        property real peekDx: 0
        property real lastMotionTime: 0
        property real lastMotionDistance: 0
        property real lastMotionSpeed: 0
        function enterPeek() {
            if (peekContact || !swipe.active) return
            peekDistance = startedOnHome ? homeTravel : root.gestureDistance
            contactDistance = peekDistance
            peekDx = root.gestureDx
            peekContact = true; pauseArmed = true
            holdForRecents.stop()
            root.openRecents(true)
            Qt.callLater(function() { if (peekContact && root.taskTransitionActive) root.taskMove(root.taskCardBounds(root.taskTransitionApp)) })
        }
        property point holdAnchor: Qt.point(-10000, -10000)
        function updateHold(point, distance) {
            const time = Date.now()
            const dt = Math.max(1, time - lastMotionTime)
            const speed = (distance - lastMotionDistance) * 1000 / dt
            // Recognise a deliberate deceleration/stop. These are shell
            // heuristics, not private Apple thresholds. Sparse event streams
            // still have a tolerant dwell fallback below.
            const stopped = lastMotionSpeed > 180 && speed < 90 && speed > -100
            lastMotionTime = time; lastMotionDistance = distance
            lastMotionSpeed = speed
            if (distance > 70 && stopped) { enterPeek(); return }
            if (distance <= 70) { holdForRecents.stop(); pauseArmed = false; return }
            // Anchor the pause window instead of resetting on every input
            // sample. Small finger tremors should not make Recents unreachable.
            if (!holdForRecents.running || Math.hypot(point.x - holdAnchor.x, point.y - holdAnchor.y) > 12) {
                holdAnchor = Qt.point(point.x, point.y)
                pauseArmed = false
                holdForRecents.restart()
            }
        }
        Timer {
            id: holdForRecents
            interval: 220
            onTriggered: {
                if (swipe.active && edge.kind === "home" && (edge.startedOnHome ? edge.homeTravel : root.gestureDistance) > 70) {
                    edge.enterPeek()
                }
            }
        }
    }
    // z -1: below every page (home is also z 0 and declared earlier), and the
    // wallpaper above it takes no input, so presses fall through to strips.
    Item {
        id: gestureLayer
        anchors.fill: parent
        z: -1
        // Swipe up anywhere on the open control center to dismiss it.
        EdgeSwipe { objectName: "dismissSurface"; kind: "dismiss"; sign: -1; anchors.fill: parent; commitDistance: 90 }
        // Top edge: the left part (status icons) pulls the control center, the
        // rest pulls the notification cover sheet down over the page.
        EdgeSwipe { objectName: "pullEdge"; kind: "pull"; x: 0; y: 0; width: parent.width * 0.4; height: 48; commitDistance: 90 }
        EdgeSwipe { objectName: "notifyEdge"; kind: "notify"; x: parent.width * 0.4; y: 0; width: parent.width * 0.6; height: 64; commitDistance: 140 }
        // Back works from either side edge (swipe inward), like Android/ColorOS.
        EdgeSwipe { objectName: "backEdge"; kind: "back"; horizontal: true; x: 0; y: 60; width: 22; height: parent.height - 108; commitDistance: root.backCommitDistance }
        EdgeSwipe { objectName: "backEdgeRight"; kind: "back"; sign: -1; horizontal: true; x: parent.width - 22; y: 60; width: 22; height: parent.height - 108; commitDistance: root.backCommitDistance }
        EdgeSwipe {
            id: homeEdge
            parent: root
            // Own the system bottom-edge gesture above app content; app
            // controls must not steal the press before the hold is recognised.
            z: 2.8
            objectName: "homeButton"
            kind: "home"; sign: -1
            x: 0; y: parent.height - 48; width: parent.width; height: 48
            visible: !root.locked
            Accessible.role: Accessible.Button
            Accessible.name: "Home"
            Accessible.description: "Tap to go Home; swipe up and pause for recent apps; hold for Circle to Search"
            Accessible.onPressAction: root.goHome()
            TapHandler { id: homeTap; objectName: "homeTap"; longPressThreshold: 0.45; onTapped: root.goHome(); onLongPressed: root.startCircleSearch() }
        }
    }
    // Swipe surface sits beneath the lock content (which never moves under the
    // handler) and measures in shell coordinates, so window scaling is irrelevant.
    Item {
        id: unlockSurface
        property var samples: []
        anchors.fill: parent
        z: 0
                    DragHandler {
            id: unlockDrag
            target: null
            xAxis.enabled: false
            enabled: root.locked && !appearance.visible
            onActiveChanged: {
                if (active) {
                    lockSpring.stop(); unlockSurface.samples = []
                    root.homeOrigin = Qt.point(root.width / 2, root.height / 2)
                    root.arrivalPrepare("home"); return
                }
                if (!root.locked) return
                const v = root.releaseVelocity(unlockSurface.samples)
                const flick = root.lockDrag < -32 && v < -500
                if (root.lockDrag < -70 || flick) root.commitUnlock(v)
                else root.cancelUnlock(v)
            }
            onCentroidChanged: {
                if (!active) return
                const now = unlockSurface.mapFromItem(null, centroid.scenePosition)
                const start = unlockSurface.mapFromItem(null, centroid.scenePressPosition)
                const dy = now.y - start.y
                // Downward pulls rubber-band; upward follows the finger 1:1.
                root.lockDrag = dy < 0 ? dy : dy * 0.15
                unlockSurface.samples = unlockSurface.samples.concat([{ t: Date.now(), d: dy }]).slice(-8)
            }
        }
    }
    // ---- Circle to search overlay ------------------------------------------
    Item {
        id: circleSearch
        objectName: "circleSearch"
        anchors.fill: parent
        z: 30
        visible: root.searchMode !== "" && (root.searchMode !== "closing" || searchIn.value > 0.01)
        Spring { id: searchIn; precision: 0.002; onRested: if (target === 0) { root.searchMode = ""; searchShot.source = "" } }
        Spring { id: sheetSpring; precision: 0.001 }
        Spring { id: selectPop; precision: 0.001 }
        // If the selection would sit under the sheet, the frozen screen rides
        // up with the sheet's spring so the selection stays in view.
        readonly property real sheetTop: height - sheet.height - 10
        readonly property real lift: Math.max(0, root.searchRect.y + root.searchRect.height + 16 - sheetTop) * sheetSpring.value
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: searchIn.value }
        Item {
        id: frozenLayer
        anchors.fill: parent
        transform: Translate { y: -circleSearch.lift }
        Image {
            id: searchShot
            objectName: "searchShot"
            width: root.width; height: root.height
            transformOrigin: Item.Center
            scale: 1 - 0.03 * searchIn.value
            smooth: true
        }
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.18 * searchIn.value; visible: root.searchMode !== "result" }
        // Selection: everything outside it dims, the selection pops slightly.
        Item {
            anchors.fill: parent
            visible: root.searchMode === "result" || (root.searchMode === "closing" && root.searchRect.width > 0)
            opacity: searchIn.value
            readonly property rect r: root.searchRect
            readonly property color veil: "#8c000000"
            Rectangle { x: 0; y: -root.height; width: parent.width; height: parent.r.y + root.height; color: parent.veil }
            Rectangle { x: 0; y: parent.r.y + parent.r.height; width: parent.width; height: parent.height - y; color: parent.veil }
            Rectangle { x: 0; y: parent.r.y; width: parent.r.x; height: parent.r.height; color: parent.veil }
            Rectangle { x: parent.r.x + parent.r.width; y: parent.r.y; width: parent.width - x; height: parent.r.height; color: parent.veil }
            Rectangle {
                objectName: "searchSelection"
                x: parent.r.x; y: parent.r.y; width: parent.r.width; height: parent.r.height
                radius: 18; color: "transparent"
                border.width: 2.5; border.color: "#ffffff"
                scale: 0.94 + 0.06 * selectPop.value
                Rectangle { anchors.fill: parent; anchors.margins: -5; radius: 22; color: "transparent"; border.width: 3; border.color: root.accent; opacity: 0.45 }
            }
        }
        // Soft glowing frame around the display while drawing.
        Rectangle {
            anchors.fill: parent; anchors.margins: 3
            radius: 44; color: "transparent"
            border.width: 3; border.color: root.accent
            opacity: (root.searchMode === "draw" ? 0.85 : 0.25) * searchIn.value
            Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 40; color: "transparent"; border.width: 6; border.color: root.accent; opacity: 0.3 }
        }
        Text {
            visible: root.searchMode === "draw"
            anchors.horizontalCenter: parent.horizontalCenter
            y: 64 + 12 * (1 - searchIn.value)
            opacity: searchIn.value
            text: "Circle or scribble to search"
            color: "#ffffff"; style: Text.Raised; styleColor: "#66000000"
            font.family: root.typeface; font.pixelSize: 15; font.weight: Font.DemiBold
        }
        }
        // The stroke, drawn as the finger moves.
        Canvas {
            id: strokeCanvas
            anchors.fill: parent
            opacity: root.searchMode === "draw" ? 1 : Math.max(0, 1 - selectPop.value * 1.6)
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                const pts = root.searchStroke
                if (pts.length < 2) return
                ctx.lineCap = "round"; ctx.lineJoin = "round"
                for (const pass of [{ w: 14, c: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35) }, { w: 5, c: "#ffffff" }]) {
                    ctx.beginPath(); ctx.lineWidth = pass.w; ctx.strokeStyle = pass.c
                    ctx.moveTo(pts[0].x, pts[0].y)
                    for (let i = 1; i < pts.length; ++i) ctx.lineTo(pts[i].x, pts[i].y)
                    ctx.stroke()
                }
            }
        }
        MouseArea {
            objectName: "searchSurface"
            anchors.fill: parent
            enabled: root.searchMode === "draw" || root.searchMode === "result"
            onPressed: mouse => {
                if (root.searchMode === "result") return
                root.searchStroke = [Qt.point(mouse.x, mouse.y)]
            }
            onPositionChanged: mouse => {
                if (root.searchMode !== "draw") return
                root.searchStroke = root.searchStroke.concat([Qt.point(mouse.x, mouse.y)])
                strokeCanvas.requestPaint()
            }
            onReleased: mouse => {
                if (root.searchMode === "draw") root.finishStroke()
                else if (mouse.y < sheet.y) root.endCircleSearch()
            }
        }
        // Result sheet.
        Rectangle {
            id: sheet
            objectName: "searchSheet"
            x: 10; width: parent.width - 20
            height: Math.min(parent.height * 0.44, 380)
            y: parent.height - (height + 10) * sheetSpring.value
            visible: sheetSpring.value > 0.005
            radius: 32
            color: "#d91c1f26"
            border.width: 1; border.color: "#26ffffff"
            Frost { anchors.fill: parent; z: -1; radius: parent.radius; backdrop: searchShot; tint: "#331c1f26" }
            MouseArea { anchors.fill: parent }   // swallow taps on the sheet
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 36; height: 4; radius: 2; color: "#55ffffff" }
            Row {
                x: 16; y: 22; spacing: 12
                // Preview of the circled area.
                Rectangle {
                    width: 72; height: 72; radius: 14; clip: true; color: "#20ffffff"
                    readonly property real k: Math.min(width / Math.max(1, root.searchRect.width), height / Math.max(1, root.searchRect.height))
                    Image {
                        source: searchShot.source
                        width: root.width * parent.k; height: root.height * parent.k
                        x: (parent.width - root.searchRect.width * parent.k) / 2 - root.searchRect.x * parent.k
                        y: (parent.height - root.searchRect.height * parent.k) / 2 - root.searchRect.y * parent.k
                        smooth: true
                    }
                }
                Column {
                    spacing: 8; width: sheet.width - 32 - 84
                    Text { text: "Search this"; color: "#ffffff"; font.family: root.typeface; font.pixelSize: 17; font.weight: Font.DemiBold }
                    TextField {
                        id: searchQuery
                        objectName: "searchQuery"
                        width: parent.width; height: 38
                        placeholderText: "Search apps and notes"
                        color: "#ffffff"; placeholderTextColor: "#99ffffff"
                        font.family: root.typeface; font.pixelSize: 14
                        leftPadding: 14
                        background: GlassSurface { radius: 19; tint: "#26ffffff"; backdrop: searchShot; border.width: 0 }
                    }
                }
            }
            ListView {
                id: searchList
                objectName: "searchResults"
                x: 8; y: 110; width: sheet.width - 16; height: sheet.height - y - 34
                clip: true; spacing: 2
                model: root.searchMode === "" ? [] : root.searchResults(searchQuery.text)
                delegate: ItemDelegate {
                    id: result
                    required property var modelData
                    objectName: "searchResult_" + modelData.app
                    width: searchList.width; height: 52
                    background: Rectangle { radius: 14; color: result.down ? "#30ffffff" : result.hovered ? "#18ffffff" : "transparent" }
                    contentItem: Row {
                        spacing: 12
                        AppIcon { y: 4; size: 36; app: result.modelData.app }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: result.modelData.title; color: "#ffffff"; font.family: root.typeface; font.pixelSize: 15 }
                            Text { text: result.modelData.detail; color: "#a6ffffff"; font.family: root.typeface; font.pixelSize: 12; elide: Text.ElideRight; width: searchList.width - 80 }
                        }
                    }
                    onClicked: {
                        const app = result.modelData.app
                        root.endCircleSearch()
                        if (root.page === "home") root.openPage(app, root.iconPoint(app))
                        else if (root.page !== app) root.openPage(app)
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter; y: sheet.height - 26
                text: "On-device search · no web results"
                color: "#80ffffff"; font.family: root.typeface; font.pixelSize: 11
            }
        }
    }
    // iOS-style banner notification.
    GlassSurface {
        id: bannerItem
        objectName: "banner"
        z: 6
        visible: bannerSpring.value > 0.002
        x: 10; width: parent.width - 20; height: 68; radius: 22
        y: -height - 10 + (height + 46) * bannerSpring.value + Math.min(0, bannerDrag.activeTranslation.y)
        tint: "#d92c2c2e"
        backdrop: root.locked ? mountainBackdrop : root.appPages.indexOf(root.page) >= 0 ? root.motionFor(root.page).host : homeWallpaper
        AppIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 38; app: root.banner.app }
        Column {
            x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 120
            Text { text: root.banner.title; color: "#ffffff"; font.family: root.typeface; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { width: parent.width; text: root.banner.body; color: "#d9ffffff"; font.family: root.typeface; font.pixelSize: 13; elide: Text.ElideRight }
        }
        Text { anchors.right: parent.right; anchors.rightMargin: 16; y: 14; text: "now"; color: "#99ffffff"; font.family: root.typeface; font.pixelSize: 12 }
        TapHandler {
            onTapped: {
                bannerSpring.go(0, null, 0.3, 1)
                root.dismissNotification(root.notifications.length ? root.notifications[0].key : -1)
                if (!root.locked) root.launchFrom(root.banner.app, null)
            }
        }
        DragHandler {
            id: bannerDrag
            target: null; xAxis.enabled: false
            onActiveChanged: if (!active && activeTranslation.y < -20) bannerSpring.go(0, null, 0.26, 1)
        }
    }
    onPageChanged: {
        if (appPages.indexOf(page) >= 0) recentApps = [page].concat(recentApps.filter(a => a !== page))
        ccSettle()
        // Leaving home always closes the launcher (fading if it is still up).
        if (page !== "home" && launcherMode !== "" && launcherSpring.target !== 0) launcherSpring.go(0, null, 0.2, 1)
        if (page !== "lock") { coverReturn = ""; notesExpanded = false }
        // Do not leave keyboard input attached to retained, exiting content.
        root.forceActiveFocus()
        if (page !== "lock" && appearance.visible) appearance.close()
        if (page === "terminal") Qt.callLater(startTerminal)
    }
}
