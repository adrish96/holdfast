import AppKit

/// Where the panel and the pages go: the top edge touches the menu bar, the left edge follows the icon.
enum Place {
    static func frame(size: NSSize, icon: NSRect, screen: NSRect) -> NSRect {
        let x = max(screen.minX + 8, min(icon.minX, screen.maxX - 8 - size.width))
        return NSRect(x: x, y: icon.minY - size.height, width: size.width, height: size.height)
    }
    /// The icon's button is a little lower than the menu bar. What opens under it touches the bar itself.
    static func toBar(_ button: NSRect, visible: NSRect) -> NSRect {
        guard visible.maxY < button.minY else { return button }
        return NSRect(x: button.minX, y: visible.maxY, width: button.width, height: button.maxY - visible.maxY)
    }
    /// A press on the icon closes what is open, and must not open it again.
    static func isIconClick(mouse: NSPoint, buttons: Int, icon: NSRect) -> Bool { buttons != 0 && icon.contains(mouse) }
}

/// A window under the icon. It takes the keyboard while the app in front stays in front.
class HandWindow: NSPanel {
    convenience init(_ title: String, width: CGFloat, level: NSWindow.Level) {
        self.init(contentRect: NSRect(x: 0, y: 0, width: width, height: 100), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        self.title = title; self.level = level; isReleasedWhenClosed = false; isRestorable = false; hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]; animationBehavior = .none
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        allowsToolTipsWhenApplicationIsInactive = true // Holdfast is almost never the active app.
    }
    override var canBecomeKey: Bool { true }
    /// macOS would move the pages a little and the panel not. Both stay where `Place` puts them.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    /// macOS beeps for a key that means nothing here. A window that nobody sees, as in the tests, stays silent.
    override func noResponder(for selector: Selector) { if isVisible { super.noResponder(for: selector) } }
}

/// What is open under the icon. Never more than one thing.
enum Open {
    case panel(MenuPanel), page(Panel)
    @MainActor var window: HandWindow { switch self { case .panel(let panel): panel.window; case .page(let page): page.window } }
}

/// Everything that can mean the user went somewhere else.
@MainActor final class Signs {
    enum Sign { case away, press, ownApp, screens }
    private var watches: [(NotificationCenter, NSObjectProtocol)] = [], mouse: [Any] = []

    init(withMouse: Bool, _ said: @escaping @MainActor (Sign) -> Void) {
        let places = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            watches.append((places, places.addObserver(forName: name, object: nil, queue: nil) { note in
                // Only the number of the app is read. Holdfast never holds something that could quit an app (R211).
                let isOwn = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as AnyObject?)?.processIdentifier == getpid()
                MainActor.assumeIsolated { said(isOwn ? .ownApp : .away) }
            }))
        }
        watches.append((.default, NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { said(.screens) } }))
        guard withMouse else { return }
        // Some clicks, such as one on a menu bar icon, leave the keyboard where it is. Clicks need no permission. Keys would.
        let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        mouse = [NSEvent.addGlobalMonitorForEvents(matching: presses) { _ in MainActor.assumeIsolated { said(.away) } },
                 // Holdfast's own windows are the open one, the icon, and small ones of macOS such as a field's right-click menu.
                 NSEvent.addLocalMonitorForEvents(matching: presses) { event in MainActor.assumeIsolated { said(.press) }; return event }].compactMap { $0 }
    }
    func stop() { watches.forEach { $0.0.removeObserver($0.1) }; watches = []; mouse.forEach(NSEvent.removeMonitor); mouse = [] }
}
