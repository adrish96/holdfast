import AppKit
import UniformTypeIdentifiers
import UserNotifications

/// macOS notifications. Sent at the moment, never planned ahead: a planned one would still appear after an undo or an exit.
enum Notifications {
    private final class Shown: NSObject, UNUserNotificationCenterDelegate, Sendable {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    }
    private static let shown = Shown()
    /// Only a real app may use these. A test or a program outside an app would crash.
    private static var center: UNUserNotificationCenter? {
        guard Bundle.main.bundleIdentifier == "local.holdfast.app" else { return nil }
        let center = UNUserNotificationCenter.current(); center.delegate = shown; return center
    }

    static func show(_ title: String, _ text: String) {
        let content = UNMutableNotificationContent(); content.title = title; content.body = text
        center?.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
    static func ask(_ then: @escaping @MainActor () -> Void) {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in DispatchQueue.main.async { MainActor.assumeIsolated(then) } }
    }
    static func isRefused(_ then: @escaping @MainActor (Bool) -> Void) {
        center?.getNotificationSettings { settings in
            let refused = settings.authorizationStatus == .denied
            DispatchQueue.main.async { MainActor.assumeIsolated { then(refused) } }
        }
    }
}

/// Other browsers on this Mac: apps that open both web addresses and web pages. Looks at the list macOS keeps, and opens nothing.
enum Browsers {
    static func installed() -> [String] {
        guard let page = URL(string: "https:") else { return [] }
        let addresses = Set(NSWorkspace.shared.urlsForApplications(toOpen: page)), pages = Set(NSWorkspace.shared.urlsForApplications(toOpen: UTType.html))
        let names = addresses.intersection(pages).map { $0.deletingPathExtension().lastPathComponent }
        return Array(Set(names)).filter { !$0.hasPrefix("Brave Browser") && $0 != "Holdfast" }.sorted()
    }
}
