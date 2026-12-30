import Foundation

/// Hosts files used by both the editor tests and the rescue script tests (docs/plan/chunk-2.md).
enum Fixtures {
    static let u1 = "127.0.0.1 localhost\n"
    static let u2 = "10.0.0.5 nas # mine\n"
    static let begin = "# BEGIN HOLDFAST\n"
    static let end = "# END HOLDFAST\n"
    static let tagged = "0.0.0.0 x.com # holdfast\n:: x.com # holdfast\n"

    static let macOS = """
        ##
        # Host Database
        #
        # localhost is used to configure the loopback interface
        # when the system is booting.  Do not change this entry.
        ##
        127.0.0.1\tlocalhost
        255.255.255.255\tbroadcasthost
        ::1             localhost

        """

    static func crlf(_ text: String) -> String { text.replacingOccurrences(of: "\n", with: "\r\n") }

    /// Files with nothing of Holdfast's in them.
    static let clean: [(name: String, bytes: Data)] = [
        ("C1", Data(macOS.utf8)),
        ("C2", Data((u1 + u2.dropLast()).utf8)),
        ("C3", Data(crlf(u1 + u2.dropLast()).utf8)),
        ("C4", Data()),
        ("C5", Data("\n".utf8)),
        ("C6", Data("\n\n\(u1)10.0.0.5\tnas  \t\r\n\r\n   \n10.0.0.6 tv\r\n\n\n".utf8)),
        ("C7", Data([0xEF, 0xBB, 0xBF]) + Data(u1.utf8) + Data("# caf".utf8) + Data([0xE9]) + Data("\n".utf8)),
        ("C8", Data("0.0.0.0 reddit.com\n# notes on # BEGIN HOLDFAST\n".utf8)),
        ("C9", Data((0..<20_000).map { "0.0.0.0 ads\($0).example\n" }.joined().utf8)),
    ]

    /// Damaged files, and exactly what must be left of each after cleaning.
    static let damaged: [(name: String, bytes: Data, cleaned: Data)] = [
        ("D1", begin + tagged + u1 + u2, u1 + u2),
        ("D2", tagged + end + u1 + u2, u1 + u2),
        ("D3", tagged + u1 + tagged + u2, u1 + u2),
        ("D4", begin + tagged + end + u1 + begin + tagged + end + u2, u1 + u2),
        ("D5", end + tagged + begin + u1, u1),
        ("D6", begin + tagged + u1 + begin + tagged + end + u2, u1 + u2),
        ("D7", u1 + begin + tagged + end + u2, u1 + u2),
        ("D8", crlf(begin + tagged + end + u1), crlf(u1)),
        ("D9", begin + tagged + "127.0.0.1 x.com\n" + end + u1, u1),
        ("D11", (begin + tagged + end).replacingOccurrences(of: "\n", with: " \n") + tagged.replacingOccurrences(of: "\n", with: "\t\n") + u1 + u2, u1 + u2),
        ("D10", begin + tagged + end + u2.dropLast(), String(u2.dropLast())),
    ].map { ($0.0, Data($0.1.utf8), Data($0.2.utf8)) }
}
