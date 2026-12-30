import AppKit
import HoldfastClient
import HoldfastCore
import HoldfastStatus

/// The one setting the app keeps. Counting visits is turned off in the counts file itself.
struct Settings {
    var store: UserDefaults? = .standard
    var wantsNotices: Bool { get { store?.object(forKey: "notifications") as? Bool ?? true } nonmutating set { store?.set(newValue, forKey: "notifications") } }
}

/// Everything outside the app: the service, the files, the clocks. Tests replace it.
@MainActor struct World {
    var send: (Client.Request, @escaping @MainActor (Answer?) -> Void) -> Void
    var files = HoldfastFiles()
    var now: () -> Double = { Date().timeIntervalSince1970 }
    var steady: () -> Double = { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
    var zone = TimeZone.current
    var isBraveOpen: () -> Bool = { BraveStatus.isBraveOpen() }
    var awake: () -> Double = { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
    var showsWindows = true, showsIcon = true
    var settings = Settings()
    /// Shows a notification: title and text.
    var notify: (String, String) -> Void = { Notifications.show($0, $1) }
    /// Asks macOS for permission. Shows macOS's own question the first time.
    var askToNotify: (@escaping @MainActor () -> Void) -> Void = { Notifications.ask($0) }
    /// Whether the user has told macOS not to show Holdfast's notifications.
    var isRefused: (@escaping @MainActor (Bool) -> Void) -> Void = { Notifications.isRefused($0) }
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    /// The part of the screen that a window may use. The screen is the one with the middle of its top edge.
    var screen: (NSWindow) -> NSRect = { window in
        let top = NSPoint(x: window.frame.midX, y: window.frame.maxY - 1)
        return (NSScreen.screens.first { $0.frame.contains(top) } ?? .main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 800)
    }
    /// Where the icon is, and its whole screen. Its button is as high as the menu bar. Its window is higher.
    var icon: (NSStatusItem?) -> (place: NSRect, screen: NSRect)? = { item in
        guard let button = item?.button, let window = button.window, let screen = window.screen ?? NSScreen.main else { return nil }
        let place = Place.toBar(window.convertToScreen(button.convert(button.bounds, to: nil)), visible: screen.visibleFrame)
        return screen.frame.intersects(place) ? (place, screen.frame) : nil // macOS puts an icon that has no room out of sight.
    }
    /// Puts a window in front, with or without the keyboard.
    var present: (NSWindow, Bool) -> Void = { $1 ? $0.makeKeyAndOrderFront(nil) : $0.orderFrontRegardless() }
    var takeAway: (NSWindow) -> Void = { $0.orderOut(nil) }
    /// Says words aloud for VoiceOver.
    var speak: (NSWindow, String) -> Void = { NSAccessibility.post(element: $0, notification: .announcementRequested, userInfo: [.announcement: $1, .priority: NSAccessibilityPriorityLevel.high.rawValue]) }
    var isActive: () -> Bool = { NSApp.isActive }
    /// Lets the app before Holdfast come back to the front.
    var stepBack: () -> Void = { NSApp.hide(nil) }
    /// Tells macOS that nothing belongs to the icon any more, so it is no longer lit.
    var unlight: (NSStatusItem?) -> Void = { $0?.expandedInterfaceSession?.cancel() }
    var otherBrowsers: () -> [String] = { Browsers.installed() }

    static func real(service: String = Client.serviceName) -> World {
        let client = Client(service: service)
        return World(send: { request, reply in
            // The answer can take a moment, so the app never waits for it on the main thread.
            DispatchQueue.global(qos: .userInitiated).async {
                let answer = client.send(request)
                DispatchQueue.main.async { MainActor.assumeIsolated { reply(answer) } }
            }
        })
    }
}

/// The menu bar item, its panel and its windows. It learns about a block from `current.json`, and asks the service only during one.
@MainActor final class Controller: NSObject, NSApplicationDelegate, @MainActor NSStatusItemExpandedInterfaceDelegate {
    var world: World
    private(set) var state: AppState
    /// What is open under the icon, and Setup while something else is open over it.
    private(set) var now: Open?
    private var aside: Panel?
    var menu: MenuPanel? { if case .panel(let panel) = now { panel } else { nil } }
    var page: Panel? { if case .page(let page) = now { page } else { nil } }
    var panels: [Panel] { [aside, page].compactMap { $0 } }
    /// Closed pages that come back as they were, and until when. In memory only.
    private var kept: [(page: Panel, until: Double)] = []
    /// Problems to tell once nothing else is open.
    private var waiting: [String] = []
    private var signs: Signs?, spot: (place: NSRect, screen: NSRect)?
    private var item: NSStatusItem?, watch: DispatchSourceFileSystemObject?, timer: Timer?
    private var details: Details?, didAnswer = true, isRunning = false
    private var notices = NoticeRule(), breaks = BreakRule(), lastNames = ""
    private(set) var areNoticesRefused = false
    /// Something the open setup window should say.
    var message: String?
    var counts: VisitCounts { world.files.counts }

    init(world: World) {
        self.world = world
        state = AppState(list: [], now: world.now(), steady: world.steady())
        super.init()
        refresh()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        isRunning = true
        if world.showsIcon {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let icon = NSImage(systemSymbolName: "hand.raised.fill", accessibilityDescription: nil); icon?.isTemplate = true
            item.button?.image = icon; item.button?.imagePosition = .imageLeading; item.expandedInterfaceDelegate = self
            self.item = item
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: .NSSystemClockDidChange, object: nil)
        watchFolder()
        counts.prune(zone: world.zone)
        checkPermission()
        refresh()
        if state.block != nil { askStatus() }
    }

    /// The folder, because the files in it are replaced and not edited.
    private func watchFolder() {
        let folder = Darwin.open(world.files.data, O_EVTONLY | O_CLOEXEC)
        guard folder >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        source.setCancelHandler { Darwin.close(folder) }
        source.resume(); watch = source
    }

    // MARK: Keeping up

    @objc func changed() {
        let had = state.block
        refresh()
        // Something new in a block, such as a new end time or a site added from Terminal.
        if state.block != nil, state.block != had { askStatus() }
    }

    func refresh() {
        let block = world.files.current
        if block == nil, let answer = details?.answer, answer.state != .idle || answer.undoSite == nil { details = nil }
        state = AppState(block: block, details: details, list: world.files.list, canReach: world.files.isInstalled && didAnswer, needsSetup: !world.files.hasStatus, now: world.now(), steady: world.steady(), zone: world.zone)
        let title = state.title
        if let button = item?.button { button.title = title.text.isEmpty ? "" : " " + title.text; button.setAccessibilityLabel(title.spoken); button.toolTip = title.spoken }
        look()
        menu?.fill(state.menu)
        panels.forEach { $0.refresh() }
        schedule()
    }

    /// Takes a look at the clocks, and says something if it is time for it.
    private func look() {
        let tick = Tick(wall: state.now, continuous: state.steady, awake: world.awake(), end: state.block?.end)
        if let block = state.block { lastNames = Wording.names(block.sites) + (block.sites.count == 1 ? " is" : " are") }
        let found = [notices.tick(tick), breaks.tick(tick)].compactMap { $0 }
        guard world.settings.wantsNotices else { return }
        for notice in found {
            switch notice {
            case .fiveMinutes: world.notify("5 minutes left", "Blocking ends at \(state.time(state.block!.end)).")
            case .ended: world.notify("The block has ended", "\(lastNames) open again.")
            case .breakTime: world.notify("Time for a break?", "You have been blocking for 90 minutes. Good time for a short break.")
            }
        }
    }

    func setNotices(_ on: Bool, asking: Bool = false) {
        world.settings.wantsNotices = on
        // macOS asks only the first time. After that this changes nothing.
        if on { world.askToNotify { [weak self] in self?.checkPermission() } }
    }
    func checkPermission() { world.isRefused { [weak self] refused in guard let self else { return }; if areNoticesRefused != refused { areNoticesRefused = refused; panels.first { $0 is StatusPanel }?.rebuild() } } }

    /// Opened again from Finder, or by the installer. Setup the first time, the status after that.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        refresh(); perform(state.needsSetup ? .setup : .status, keyboard: world.isActive()); return false
    }

    /// Seconds until the app looks again: every second while the user is looking at a block, every few seconds in a block, and not at all
    /// when nothing is blocked and nothing is open.
    var nextLook: Double? {
        let needsLook = panels.contains { $0 is SetupPanel || $0 is StatusPanel }
        if state.block == nil, needsLook { return 2 }
        // Only the end times in the panel change, once a minute.
        if state.block == nil, state.undoSite == nil { return menu == nil ? nil : 60.05 - state.now.truncatingRemainder(dividingBy: 60) }
        let isWatched = menu != nil || panels.contains { $0 is ExitPanel } || state.undoStart != nil || state.undoSite != nil
        let toNextMinute = ((state.block?.end ?? 0) - state.now).truncatingRemainder(dividingBy: 60) + 0.05
        return isWatched ? 1 : needsLook ? 2 : max(0.5, min(5, toNextMinute > 0 ? toNextMinute : 1))
    }
    private func schedule() {
        timer?.invalidate(); timer = nil
        if isRunning, let seconds = nextLook { start(timer: seconds) }
    }
    private func start(timer seconds: TimeInterval) {
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common) // Also while a control is being pressed.
        self.timer = timer
    }

    /// Sends a request and takes in the answer. Each answer says how the block stands.
    func ask(_ request: Client.Request, _ then: @escaping @MainActor (Answer?) -> Void = { _ in }) {
        world.send(request) { [weak self] answer in
            guard let self else { return }
            didAnswer = answer != nil
            if let answer { details = Details(answer: answer, at: world.steady()) }
            refresh()
            then(answer)
        }
    }
    func askStatus() { ask(.status) }

    // MARK: Under the icon

    /// macOS says when the icon was chosen, by mouse or keyboard. When it is clicked while its session is open, macOS says nothing, so
    /// Holdfast's own watch on presses sees to that. The session is kept while pages take each other's place, so the icon stays lit.
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) { iconChosen() }
    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) { left(mouse: .zero, buttons: 0, icon: .null) }
    private func endSession() { world.unlight(item) }

    func iconChosen() {
        if isSameClick { return endSession() }
        if let setup = page as? SetupPanel { setup.isDone = setup.step == .finished } // The panel takes its place. Closing first would end the session of this click.
        else if page != nil { closedByIcon = world.steady(); close(); return endSession() }
        openMenu()
    }
    /// When a click on the icon closed something. The same click must not open the panel.
    private var closedByIcon = -Double.infinity
    var isSameClick: Bool { world.steady() - closedByIcon < 0.3 }

    func openMenu() {
        guard menu == nil else { return }
        didAnswer = true; refresh()
        if state.block != nil { askStatus() } // Never when idle: asking would start the service.
        let menu = MenuPanel(app: self); menu.fill(state.menu); change(to: .panel(menu))
    }
    func closeMenu() { if menu != nil { close() } }

    /// Puts something in the place of what is open. The only way that anything opens or closes.
    private func change(to next: Open?, keyboard: Bool = true) {
        let old = now, left = page
        now = next
        if let left, left !== page {
            if left is SetupPanel, left.keeps > 0, next != nil { aside = left } else if left.keeps > 0 { kept.append((left, world.steady() + left.keeps)) }
        }
        // Read once per opening, so nothing jumps when the icon grows. Setup can be open for long, so it is read again then.
        if old == nil || left is SetupPanel, let next { spot = world.icon(item) ?? { let room = world.screen(next.window); return (NSRect(x: room.maxX, y: room.maxY, width: 0, height: 0), room) }() }
        // Setup comes back where the user dragged it.
        if let next, next.window !== old?.window { if page == nil || page !== aside { place(next.window) } else { aside = nil } }
        if signs == nil, next != nil { signs = Signs(withMouse: world.showsWindows) { [weak self] in self?.heard($0) } }
        if next == nil { signs?.stop(); signs = nil }
        page?.show()
        let gone = old?.window === next?.window ? nil : old?.window
        // When a window with the keyboard goes, macOS hands the keyboard to another one of Holdfast that is there. Setup must not get it.
        if !keyboard, let gone { world.takeAway(gone) }
        if let next { world.present(next.window, keyboard); page?.window.middle?.flashScrollers() }
        if keyboard, let gone { world.takeAway(gone) }
        if next == nil || page is SetupPanel { endSession() }
        schedule()
    }
    private func place(_ window: NSWindow) { if let spot { window.setFrame(Place.frame(size: window.frame.size, icon: spot.place, screen: spot.screen), display: false) } }
    /// The part of the screen under the menu bar, also when macOS hides the bar.
    func room(_ window: NSWindow) -> NSRect {
        var room = world.screen(window)
        if let spot, spot.screen.contains(room), room.maxY > spot.place.minY { room.size.height = spot.place.minY - room.minY }
        return room
    }

    /// Closes what is open. Setup comes back if it was there, and then a problem that waited.
    func close(wentAway: Bool = false) {
        guard now != nil else { return }
        change(to: aside.map(Open.page), keyboard: false); page?.rest()
        if !waiting.isEmpty { say(waiting.removeFirst()) }
        // After Finder brought Holdfast to the front, the app before it comes back.
        if now == nil, !wentAway, world.isActive() { world.stepBack() }
    }

    private func heard(_ sign: Signs.Sign) {
        switch sign {
        case .away: left(mouse: NSEvent.mouseLocation, buttons: NSEvent.pressedMouseButtons, icon: iconPlace)
        case .press: if Place.isIconClick(mouse: NSEvent.mouseLocation, buttons: 1, icon: iconPlace) { left(mouse: NSEvent.mouseLocation, buttons: 1, icon: iconPlace) }
        case .ownApp: if let now { world.present(now.window, true) }
        case .screens:
            left(mouse: .zero, buttons: 0, icon: .null)
            for page in panels where !world.screen(page.window).contains(page.window.frame) { spot = world.icon(item) ?? spot; place(page.window); page.fit() }
        }
    }
    private var iconPlace: NSRect { world.icon(item)?.place ?? .null }
    func lostKeyboard(_ window: NSWindow) { if now?.window === window { heard(.away) } }
    /// The user went somewhere else, or clicked the icon again.
    func left(mouse: NSPoint, buttons: Int, icon: NSRect) {
        if Place.isIconClick(mouse: mouse, buttons: buttons, icon: icon), !(page is SetupPanel) { if now != nil, !isSameClick { closedByIcon = world.steady(); close() }; return }
        if let page, world.steady() < page.staysUntil { return }
        close(wentAway: true)
    }

    /// The small arrow at the top left.
    func back() {
        guard let page else { return }
        switch page.way {
        case .status: perform(.status)
        case .setup: perform(.setup)
        case .panel: if page is SetupPanel { close(wentAway: true) }; openMenu(); menu?.rest()
        }
    }

    /// A problem that comes when the user is already elsewhere. It never takes the keyboard, and stays for at least 10 seconds.
    func say(_ words: String) {
        if (page as? MessagePanel)?.words == words || waiting.contains(words) { return }
        guard now == nil || page is SetupPanel else { return waiting.append(words) }
        let message = MessagePanel(app: self, words); message.staysUntil = world.steady() + 10
        message.window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary] // Or it would close unseen on the Space that the user left.
        open(message, keyboard: false); message.rest(); world.speak(message.window, words)
    }

    func perform(_ action: Action, keyboard: Bool = true) {
        // Says what went wrong, and nothing when all is well: the menu bar already shows it.
        let report: @MainActor (Answer?) -> Void = { [weak self] answer in
            guard let self, let words = problem(answer, zone: world.zone) else { return }
            say(words)
        }
        switch action {
        case .start(let seconds): close(); ask(.start(seconds: seconds), report)
        case .extend(let seconds): close(); ask(.extend(seconds: seconds), report)
        case .undoStart: close(); ask(.undoStart, report)
        case .undoAdd: close(); ask(.undoAdd, report)
        case .otherLength: open(LengthPanel(app: self))
        case .addSite, .list: open(ListPanel(app: self))
        case .exit: open(ExitPanel(app: self))
        case .status: checkPermission(); open(StatusPanel(app: self), keyboard: keyboard)
        case .help: open(HelpPanel(app: self))
        case .fix: open(MessagePanel(app: self, "Holdfast may not be fully installed. In the Holdfast folder, run: make install. If sites are stuck, run: \(Wording.rescue)"))
        case .setup: open(SetupPanel(app: self), keyboard: keyboard)
        case .quit: exit(0)
        }
    }

    /// Opens a page in the place of what is open. One that is open or kept comes back as it was.
    func open(_ new: Panel, keyboard: Bool = true) {
        kept.removeAll { $0.until <= world.steady() }
        let page = new is MessagePanel ? new : (panels + kept.map(\.page)).first { type(of: $0) == type(of: new) } ?? new, isSwap = now != nil && page !== self.page
        kept.removeAll { $0.page === page }
        if isSwap || now == nil { page.way = page is SetupPanel ? .panel : self.page is StatusPanel ? .status : self.page is SetupPanel ? .setup : .panel }
        change(to: .page(page), keyboard: keyboard)
        if isSwap { page.rest() }
    }
    func panelLeft(_ panel: Panel) { if page === panel { close() } }

    // MARK: Helpers

    func brave(_ sites: [Site]) -> BraveStatus { world.files.brave(for: sites, isBlocking: state.block != nil, isOpen: world.isBraveOpen(), now: world.now()) }
    /// Whether Brave's extension still has to be allowed on these sites.
    func needsOK(_ sites: [Site]) -> Bool { if case .full = brave(sites).normal { return false }; return !sites.allSatisfy { Site.defaults.contains($0) } }

    /// The status window: the block first, then one row for each browser.
    var statusRows: [String] {
        let first: String
        if state.isEnding { first = "The block has ended, but the hosts file could not be cleaned. Holdfast is still trying. To fix it now, run: \(Wording.rescue)" }
        else if let block = state.block { first = "Blocking \(Wording.names(block.sites)) until \(state.time(block.end)). \(Wording.minutesLeft(block.end, state.now)) min left." }
        else { first = "Nothing is blocked. \(state.list.count) \(state.list.count == 1 ? "site is" : "sites are") on your list." }
        var trouble: [String] = []
        if let block = state.block, !state.isEnding {
            switch state.canReach ? state.details?.answer.health ?? .ok : .notRunning {
            case .ok, .hostsNotClean: break
            case .notRunning: trouble = ["Needs attention: the service is not running, so the block may not end by itself. Restart the Mac. If sites are still blocked after \(state.time(block.end)), run: \(Wording.rescue)"]
            case .hostsNotBlocking: trouble = ["Needs attention: the hosts file could not be changed, so some sites may open. Check that /etc/hosts is an ordinary, unlocked file. Holdfast keeps trying."]
            case .cannotSave: trouble = ["Needs attention: the block could not be saved, so restarting the Mac may end it early. Check that your disk is not full. Holdfast keeps trying."]
            }
        }
        return [first] + trouble + browserRows
    }
    var browserRows: [String] {
        let sites = state.block.map { $0.sites.compactMap { try? Site($0) } } ?? state.list
        let brave = Wording.browsers(brave(sites), isBlocking: state.block != nil).dropLast()
        return brave + (["Safari"] + world.otherBrowsers().filter { $0 != "Safari" }).map(Wording.basicCover) + [Wording.tor]
    }
}
