import AppKit
import Testing
@testable import HoldfastApp
@testable import HoldfastClient
@testable import HoldfastCore
@testable import HoldfastStatus
@testable import holdfast
@testable import holdfastd

@Suite struct Notices {
    /// Runs a day on pretend clocks. `plan` says for each second what the end of the block is.
    struct Day {
        var wall = 1_800_000_000.0, continuous = 100.0, awake = 100.0, end: Double?
        var rule = NoticeRule(), breaks = BreakRule(), said: [(Notice, Double)] = [], every = 1.0
        mutating func look() { let t = Tick(wall: wall, continuous: continuous, awake: awake, end: end); for notice in [rule.tick(t), breaks.tick(t)].compactMap({ $0 }) { said.append((notice, continuous - 100)) } }
        mutating func pass(_ seconds: Double) { var left = seconds; while left > 0 { let step = min(every, left); wall += step; continuous += step; awake += step; left -= step; if let end, wall >= end { self.end = nil }; look() } }
        mutating func sleep(_ seconds: Double) { wall += seconds; continuous += seconds; look() }
        mutating func start(_ seconds: Double) { end = wall + seconds; look() }
        var notices: [Notice] { said.map(\.0) }
    }

    @Test(arguments: [1.0, 5.0]) func R306_twoNotices(_ every: Double) {
        var day = Day(); day.every = every; day.start(420); day.pass(500); #expect(day.notices == [.fiveMinutes, .ended]); #expect((120...126).contains(day.said[0].1)); #expect((420...426).contains(day.said[1].1))
    }
    @Test func R306_edgeCases() {
        for (length, expected) in [(300.0, [Notice.ended]), (301, [.fiveMinutes, .ended]), (60, [.ended])] { var day = Day(); day.start(length); day.pass(length + 20); #expect(day.notices == expected, "\(length)") }
        var longer = Day(); longer.start(600); longer.pass(360); longer.end! += 900; longer.look(); longer.pass(1200); #expect(longer.notices == [.fiveMinutes, .fiveMinutes, .ended]); #expect((1199...1202).contains(longer.said[1].1))
        for at in [10.0, 310, 580] { var gone = Day(); gone.start(600); gone.pass(at); gone.end = nil; gone.look(); gone.pass(900); #expect(!gone.notices.contains(.ended), "undo, exit or rescue at \(at)") }
    }
    @Test func R306_afterSleepOrRestart() {
        var past = Day(); past.start(1200); past.pass(60); past.sleep(3000); #expect(past.notices.isEmpty); past.end = nil; past.look(); past.pass(10); #expect(past.notices == [.ended])
        var restarted = Day(); restarted.end = restarted.wall + 180; restarted.look(); restarted.pass(200); #expect(restarted.notices == [.ended])
        var late = Day(); late.start(1200); late.pass(60); late.sleep(960); late.pass(5); #expect(late.notices.isEmpty, "3 minutes left is not 5")
    }
    @Test func R306_clockJump() { var day = Day(); day.start(3600); day.pass(60); day.wall += 7200; day.look(); day.wall += 1; day.continuous += 1; day.awake += 1; day.look(); day.end! += 7200; day.look(); day.pass(600); #expect(day.notices.isEmpty) }
    @Test func R306_stuckHostsFile() {
        var day = Day(); day.start(400); day.pass(399); let end = day.end; day.wall += 30; day.continuous += 30; day.awake += 30; day.end = end; day.look(); #expect(day.notices == [.fiveMinutes]); day.end = nil; day.look(); #expect(day.notices == [.fiveMinutes, .ended])
    }

    @Test func R308_onceAt90() {
        func breaks(_ plan: (inout Day) -> Void) -> [Double] { var day = Day(); day.every = 5; plan(&day); return day.said.filter { $0.0 == .breakTime }.map(\.1) }
        #expect(breaks { $0.start(5700); $0.pass(5700) }.map { ($0 / 60).rounded() } == [90])
        #expect(breaks { $0.start(3000); $0.pass(3360); $0.start(3000); $0.pass(3000) } == [])
        #expect(breaks { $0.start(3000); $0.pass(3240); $0.start(3000); $0.pass(3000) }.map { ($0 / 60).rounded() } == [94])
        #expect(breaks { $0.start(14_400); $0.pass(14_400) }.count == 1)
        #expect(breaks { $0.start(8000); $0.pass(3600); $0.sleep(600); $0.pass(3600) } == [])
        #expect(breaks { $0.start(8000); $0.pass(3600); $0.sleep(120); $0.pass(3600) }.count == 1)
        #expect(breaks { $0.start(5700); $0.pass(6100); $0.start(5700); $0.pass(5700) }.count == 2)
    }
    @Test func R308_restartIsNeverEarly() { var day = Day(); day.start(10_800); day.pass(3600); day.breaks = BreakRule(); day.pass(7200); #expect(day.said.filter { $0.0 == .breakTime }.map { ($0.1 / 60).rounded() } == [150]) }
}

@Suite struct Counting {
    private let utc = TimeZone(identifier: "UTC")!, reddit = try! Site("reddit.com"), x = try! Site("x.com")
    private func day(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    @Test func R310_viewDeleteOff() throws {
        let counts = VisitCounts(folder: try scratchFolder().path + "/user"), now = day("2026-12-26T10:00:00Z")
        #expect(counts.isOn); #expect(counts.rows().isEmpty); for _ in 0..<3 { counts.add(reddit, now: now, zone: utc) }; counts.add(x, now: now, zone: utc)
        #expect(counts.rows() == [.init(site: "reddit.com", day: "2026-12-26", count: 3), .init(site: "x.com", day: "2026-12-26", count: 1)])
        counts.deleteAll(); #expect(counts.rows().isEmpty); counts.turn(on: false); #expect(!counts.isOn); counts.add(reddit, now: now, zone: utc); #expect(counts.rows().isEmpty)
        counts.turn(on: true); counts.add(reddit, now: now, zone: utc); #expect(counts.rows().map(\.count) == [1])
        // Off keeps what was counted, and deleting while off stays off.
        counts.turn(on: false); #expect(counts.rows().count == 1); counts.prune(now: now, zone: utc); #expect(!counts.isOn); counts.deleteAll(); #expect(!counts.isOn); #expect(counts.rows().isEmpty)
        let fresh = VisitCounts(folder: try scratchFolder().path); fresh.turn(on: false); fresh.add(reddit); #expect(fresh.rows().isEmpty); #expect(!fresh.isOn)
    }
    @Test func R310_thirtyDays() throws {
        let folder = try scratchFolder().path, counts = VisitCounts(folder: folder), end = day("2026-12-31T12:00:00Z")
        for back in 0..<31 { counts.add(reddit, now: end.addingTimeInterval(-Double(30 - back) * 86_400), zone: utc) }
        #expect(counts.rows().count == 30); #expect(counts.rows().first?.day == "2026-12-31"); #expect(counts.rows().last?.day == "2026-12-02")
        counts.prune(now: end.addingTimeInterval(10 * 86_400), zone: utc); #expect(counts.rows().count == 20)
    }
    @Test func R310_dayChange() throws {
        let counts = VisitCounts(folder: try scratchFolder().path); counts.add(reddit, now: day("2026-12-26T23:59:00Z"), zone: utc); counts.add(reddit, now: day("2026-12-27T00:01:00Z"), zone: utc)
        counts.add(reddit, now: day("2026-12-27T00:02:00Z"), zone: TimeZone(identifier: "America/New_York")!); #expect(counts.rows().map { "\($0.day) \($0.count)" } == ["2026-12-27 1", "2026-12-26 2"])
    }
    @Test func R310_damagedFile() throws {
        for text in ["", "[{\"site\":", "\u{1}\u{2}", "{}", "[{\"site\":\"apple.com\",\"day\":\"x\",\"count\":-4},{\"site\":\"reddit.com\",\"day\":\"2026-12-26\",\"count\":-1}]", "[" + (0..<40_000).map { "{\"site\":\"a\($0).com\",\"day\":\"2026-12-26\",\"count\":1}" }.joined(separator: ",") + "]"] {
            let folder = try scratchFolder().path, counts = VisitCounts(folder: folder); try text.write(toFile: folder + "/counts.json", atomically: true, encoding: .utf8)
            counts.add(reddit, now: day("2026-12-26T10:00:00Z"), zone: utc); #expect(counts.rows() == [.init(site: "reddit.com", day: "2026-12-26", count: 1)], "\(text.prefix(40))")
        }
    }
    @Test func R310_onlySiteAndDay() throws {
        let folder = try scratchFolder().path; VisitCounts(folder: folder).add(reddit, now: day("2026-12-26T10:11:12Z"), zone: utc); #expect(try String(contentsOfFile: folder + "/counts.json", encoding: .utf8) == #"[{"count":1,"day":"2026-12-26","site":"reddit.com"}]"#)
    }
}

@MainActor @Suite(.serialized) struct AppDailyUse {
    /// Turns the app's looks into real ones: the menus, the notices and the windows together.
    private func brave(_ desk: Desk, on: Bool = true, privateOn: Bool = true, sites: [String] = ["x.com", "twitter.com", "reddit.com", "linkedin.com"], age: Double = 1) throws {
        desk.isBraveOpen = true
        let rows = [BrowserRow(browser: "Brave", on: on, sites: sites, seen: desk.mac.wall - age), BrowserRow(browser: "Brave private", on: privateOn, sites: sites, seen: desk.mac.wall - age)]
        try JSONEncoder().encode(rows).write(to: URL(filePath: desk.app.world.files.user + "/status.json"))
    }
    private let safari = "Safari: Basic cover only. New visits are blocked. Open tabs may keep working, and a VPN can get around it.", tor = "Brave's Tor windows: Not covered."

    @Test func R306_fromTheApp() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 420)); for _ in 0..<86 { desk.pass(5) }
        #expect(desk.said == ["5 minutes left: Blocking ends at 14:08.", "The block has ended: X, Reddit and LinkedIn are open again."])
        let quiet = try Desk(); quiet.app.setNotices(false); quiet.app.ask(.start(seconds: 420)); for _ in 0..<86 { quiet.pass(5) }; #expect(quiet.said.isEmpty)
        let undone = try Desk(); #expect(undone.choose("25 minutes")); undone.pass(5); #expect(undone.choose("Undo")); undone.pass(5); #expect(undone.said.isEmpty)
        let long = try Desk(); let before = { long.mac.record?.end }; long.app.ask(.start(seconds: 7200)); let end = before(); for _ in 0..<1100 { long.pass(5) }
        #expect(long.said == ["Time for a break?: You have been blocking for 90 minutes. Good time for a short break."]); #expect(before() == end)
    }

    @Test func R307_everyState() throws {
        let desk = try Desk(); desk.app.world.otherBrowsers = { ["Google Chrome", "Safari"] }; #expect(desk.choose("Status…")); let panel = try #require(desk.panel(StatusPanel.self))
        func rows() -> [String] { desk.app.refresh(); return Array(panel.words.dropFirst()) }
        let end = [safari, "Google Chrome: Basic cover only. New visits are blocked. Open tabs may keep working, and a VPN can get around it.", tor, "Notifications", "Count blocked visits", "Open setup", "Blocked visits…"]
        #expect(panel.words.first == "Nothing is blocked. 3 sites are on your list."); #expect(rows() == ["Brave: Not open. Holdfast checks it when you open it."] + end)
        let off = "Brave: Needs attention. In brave://extensions, keep Developer mode on and turn on Holdfast. In its details, turn on \"Allow access to file URLs\".", still = " New visits are still blocked."
        for on in [true, false] { for sites in [[], ["x.com", "twitter.com"], ["x.com", "twitter.com", "reddit.com", "linkedin.com"]] { for hidden in [true, false] { for age in [5.0, 9, 10, 11, 600] { for isBlocking in [false, true] {
            desk.app.ask(isBlocking ? .start(seconds: 3600) : .undoStart); if !isBlocking { #expect(desk.mac.record == nil) }
            try brave(desk, on: on, privateOn: hidden, sites: sites, age: age); let shown = rows(), isFresh = age <= (isBlocking ? 10 : 90)
            #expect(shown.contains("Brave: Fully covered.") == (on && isFresh && sites.count == 4), "\(on) \(sites.count) \(hidden) \(age) \(isBlocking)")
            if !on || !isFresh { #expect(shown.first == off + (isBlocking ? still : "")) } else { #expect(shown.contains { $0.hasPrefix("Brave, private windows") } == !hidden) }
            if isBlocking { desk.app.ask(.undoStart) }
        } } } } }
        for text in ["", "[{", "\u{1}\u{2}", "{}"] { desk.isBraveOpen = true; try text.write(toFile: desk.app.world.files.user + "/status.json", atomically: true, encoding: .utf8); #expect(rows().first == off) }
        try brave(desk, age: -3600); #expect(rows().first == off)
        desk.app.world.isRefused = { $0(true) }; desk.app.checkPermission(); #expect(panel.words.contains("macOS is not letting Holdfast show notifications. To change that, open System Settings, then Notifications, then Holdfast."))
    }

    @Test func R307_switches() throws {
        let desk = try Desk(); #expect(desk.choose("Status…")); let panel = try #require(desk.panel(StatusPanel.self)); #expect(panel.notices.state == .on); #expect(panel.counting.state == .on)
        for toggle in [panel.notices, panel.counting] { toggle.state = .off; NSApp.sendAction(try #require(toggle.action), to: toggle.target, from: toggle) }
        #expect(!desk.app.world.settings.wantsNotices); #expect(!desk.app.counts.isOn)
        // P02: one value of Holdfast's own, and nothing else.
        #expect(UserDefaults.standard.persistentDomain(forName: desk.domain)?.keys.sorted() == ["notifications"])
    }

    @Test func R310_window() throws {
        let desk = try Desk(); #expect(desk.choose("Status…")); try #require(desk.panel(StatusPanel.self)).press("Blocked visits…"); desk.rest(); let panel = try #require(desk.panel(CountsPanel.self)); #expect(panel.words == ["No blocked visits counted.", "Delete all counts…", "Close"])
        for _ in 0..<3 { desk.app.counts.add(try Site("reddit.com")) }; desk.app.counts.add(try Site("example.com")); desk.app.refresh()
        #expect((0..<panel.rows.count).map { "\(panel.cell($0, "Site")) \(panel.cell($0, "Visits"))" } == ["example.com 1", "Reddit 3"]); #expect(panel.words.contains("Brave only. Kept on this Mac for 30 days. Holdfast counts the site, not the page."))
        panel.press("Delete all counts…"); #expect(panel.words == ["Delete all counts?", "This can't be undone.", "Cancel", "Delete"]); panel.press("Cancel"); #expect(desk.app.counts.rows().count == 2)
        desk.app.counts.turn(on: false); panel.rebuild(); #expect(panel.words.prefix(2) == ["Counting is off.", "Older counts stay until you delete them."]); panel.press("Delete all counts…"); panel.press("Delete"); #expect(desk.app.counts.rows().isEmpty)
    }

    @Test func R311_everyStep() throws {
        let desk = try Desk(isNew: true); #expect(desk.menu().first == "Finish setup…"); #expect(desk.choose("Finish setup…")); let panel = try #require(desk.panel(SetupPanel.self)), ends = ["Back", "Skip this step"]
        #expect(panel.words == ["Holdfast blocks distracting sites for a time you set.", "Setup takes about five minutes. Nothing you do here leaves this Mac.", "Start"]); panel.press("Start")
        let brave2 = ["Add Holdfast to Brave.", "This lets it switch open tabs to a block page.", "If this is in the way, drag it aside.", "1. In Brave, go to brave://extensions.", "2. Turn on Developer mode, at the top right. Brave needs this for any extension that is not from its store. Leave it on, or Brave turns Holdfast off.",
                      "3. Click Load unpacked, press Command-Shift-G, paste the folder and press Return twice.", "Copy brave://extensions", "Copy the folder", "Brave may ask if Holdfast can access X, Reddit and LinkedIn. This lets it block them. It cannot see any other site."]
        #expect(panel.words == brave2 + ends); panel.press("Copy brave://extensions"); panel.press("Copy the folder"); #expect(desk.copied == ["brave://extensions", "/Library/Application Support/Holdfast/Extension"])
        try brave(desk, privateOn: false); desk.app.refresh(); #expect(panel.words == brave2 + ["Brave is connected.", "Next"] + ends); #expect(desk.menu().first != "Finish setup…"); panel.press("Next")
        #expect(panel.step == .details); #expect(panel.words.contains("In brave://extensions, open Holdfast's details and turn on \"Allow in Private\". Check that \"Allow access to file URLs\" is on: Holdfast's block page is a file on this Mac.")); try brave(desk); panel.press("Next")
        // Nothing to allow, so that step is left out.
        #expect(panel.step == .notices); #expect(desk.permissionAsked == 0); #expect(panel.words.prefix(2) == ["Holdfast can tell you when five minutes are left, when a block ends, and when it may be time for a break.", "macOS will ask if that is all right."]); panel.press("Turn on notifications"); #expect(desk.permissionAsked == 1)
        #expect(panel.words == ["Try it.", "This blocks X, Reddit and LinkedIn for 2 minutes. Open one of them in Brave and in Safari to see what happens.", "Start the practice block"] + ends); panel.press("Start the practice block")
        #expect(desk.mac.record!.end - desk.mac.record!.start == 120); #expect(panel.words.prefix(2) == ["Blocking until 14:03.", "Brave: Fully covered."]); desk.pass(130); try brave(desk); desk.app.refresh(); #expect(desk.mac.record == nil); panel.press("Next")
        #expect(panel.words == ["You are set.", "To start a block, click the Holdfast icon in the menu bar and pick a time.", "Done", "Back"]); panel.press("Done"); #expect(desk.app.panels.isEmpty)
    }

    @Test func R311_skippingEverything() throws {
        let desk = try Desk(list: #"["x.com","example.com"]"#, isNew: true); desk.app.perform(.setup); let panel = try #require(desk.panel(SetupPanel.self)); panel.press("Start"); panel.press("Skip this step"); panel.press("Skip this step"); panel.press("Skip this step"); panel.press("Skip this step")
        #expect(panel.step == .finished); #expect(desk.permissionAsked == 0); #expect(desk.mac.record == nil)
        #expect(panel.words == ["Holdfast works, but Brave is not fully covered yet.", "Brave: Not open. Holdfast checks it when you open it.", safari, tor,"You can come back to this: choose Status, then Open setup.", "Done", "Back"])
        // With an added site that Brave has not allowed, the step for it appears.
        try brave(desk); desk.app.refresh(); for _ in 0..<3 { panel.press(panel.step == .finished ? "Back" : "Back") }; #expect(panel.step == .sites); #expect(panel.words.contains("Click the Holdfast button in Brave, then click Allow example.com."))
    }

    /// The step for added sites, with one, two, four and none waiting, and with Brave closed or the extension off.
    @Test func R208_wordsForSites() throws {
        let desk = try Desk(list: #"["x.com","example.com","example.org"]"#, isNew: true); try brave(desk); desk.app.perform(.setup); let panel = try #require(desk.panel(SetupPanel.self)); panel.press("Start"); while panel.step != .sites { panel.press("Next") }
        let title = "Allow the sites you added.", mine = ["x.com", "twitter.com", "example.com", "example.org"]
        #expect(panel.words.prefix(2) == [title, "Click the Holdfast button in Brave, then click Allow for each site."])
        try brave(desk, sites: Array(mine.dropLast())); desk.app.refresh(); #expect(panel.words.prefix(2) == [title, "Click the Holdfast button in Brave, then click Allow example.org."])
        try brave(desk, sites: mine); desk.app.refresh(); #expect(panel.words.prefix(2) == [title, "Brave is ready for every site on your list."])
        // Not "ready" when nothing is known.
        try brave(desk, on: false, sites: mine); desk.app.refresh(); #expect(panel.step == .sites); #expect(panel.words.prefix(2) == [title, "Brave: needs attention. In brave://extensions, keep Developer mode on and turn on Holdfast. In its details, turn on \"Allow access to file URLs\"."])
        desk.isBraveOpen = false; desk.app.refresh(); #expect(panel.words.prefix(2) == [title, "Brave: not open. Holdfast checks it when you open it."])
        let many = try Desk(list: #"["example.com","example.org","example.net","example.edu"]"#, isNew: true); try brave(many); many.app.perform(.setup); let other = try #require(many.panel(SetupPanel.self)); other.press("Start"); while other.step != .sites { other.press("Next") }; #expect(other.words[1] == "Click the Holdfast button in Brave, then click Allow for each site.")
    }

    @Test func R311_practiceBlock() throws {
        let busy = try Desk(); busy.app.ask(.start(seconds: 3000)); busy.app.perform(.setup); let panel = try #require(busy.panel(SetupPanel.self)); panel.press("Start"); while panel.step != .practice { panel.press("Skip this step") }
        #expect(panel.words.first == "A block is already running until 14:51, so there is no need for a practice one.")
        let empty = try Desk(list: "[]"); empty.app.perform(.setup); let second = try #require(empty.panel(SetupPanel.self)); second.press("Start"); while second.step != .practice { second.press("Skip this step") }; #expect(second.words.prefix(3) == ["Your list is empty.", "Add a site first.", "Add a site…"])
    }

    @Test func R311_offeredOnlyUntilDone() throws {
        let new = try Desk(isNew: true); #expect(new.app.panels.isEmpty, "quiet at login"); _ = new.app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false); #expect(new.panel(SetupPanel.self) != nil)
        let old = try Desk(); _ = old.app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false); #expect(old.panel(SetupPanel.self) == nil); #expect(old.panel(StatusPanel.self) != nil)
    }

    /// Every limit that the evals accept, and the two found while building, in the window and in Terminal.
    @Test func R404_namesEveryLimit() throws {
        let desk = try Desk(); #expect(desk.choose("Help")); let window = try #require(desk.panel(HelpPanel.self)).words.joined(separator: "\n"), command = try Terminal().type("help limits").out
        for words in ["rescue script as administrator", "from Recovery", "turning off the service as administrator", "turning off the extension, or Brave's Developer mode, and also using a VPN, proxy or secure DNS", "keep reading a tab that was already open",
                      "any browser except Brave", "a phone or another computer", "archive, translation or web proxy", "Brave's Tor windows, Tor Browser or a virtual machine", "Login Items", "changing the Mac's clock from Recovery"] { #expect(window.contains(words), "\(words)"); #expect(command.contains(words), "\(words)") }
        #expect(window.contains("LinkedIn messages")); #expect(window.contains("Sign in with X")); #expect(window.contains("Unsent text"))
    }
}
