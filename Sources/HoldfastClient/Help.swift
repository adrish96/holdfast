/// The help text. The window and "holdfast help limits" show the same words.
public enum Help {
    public struct Section: Sendable { public let title: String, lines: [String] }

    /// Every known way around Holdfast (R404).
    public static let limits = [
        "running the rescue script as administrator",
        "editing system files from Recovery, changing the Mac's clock from Recovery, or turning off the service as administrator",
        "turning off Holdfast under Login Items in System Settings. Sites then stay blocked until you turn it on again or run the rescue script",
        "turning off the extension, or Brave's Developer mode, and also using a VPN, proxy or secure DNS",
        "turning off the extension to keep reading a tab that was already open",
        "a VPN, proxy or secure DNS in any browser except Brave, including Safari",
        "a tab already open in Safari or another browser",
        "a phone or another computer",
        "a copy of a page on an archive, translation or web proxy site",
        "Brave's Tor windows, Tor Browser or a virtual machine",
    ]

    public static let sections = [
        Section(title: "Using Holdfast", lines: [
            "Start: click the Holdfast icon and pick a time.",
            "Undo: for 30 seconds after you start a block or add a site.",
            "End early: choose Emergency exit. Wait 10 minutes, then type the sentence.",
            "If it's stuck, run: \(Wording.rescue)",
        ]),
        Section(title: "What a block affects", lines: [
            "• Every page on a site is blocked, including LinkedIn messages.",
            "• \"Sign in with LinkedIn\" or \"Sign in with X\" on other sites may fail.",
            "• Unsent text on a blocked page is lost when the block starts.",
            "• Brave's own history lists the block pages you saw, with the site and the time, as it does for every page.",
        ]),
        Section(title: "Known ways around Holdfast", lines: [
            "Holdfast slows you down. It can't stop someone who is determined. It does not cover:",
        ] + limits.map { "• \($0)" }),
    ]
}
