import Foundation
import Testing
@testable import HoldfastCore

/// The refusal for a name, or nil when it is accepted.
private func refusal(_ text: String) -> Refusal? {
    do { _ = try Site(text); return nil } catch { return error }
}
private func domain(_ text: String) -> String? { try? Site(text).domain }

@Suite struct SiteRules {
    @Test func E109_refusesEveryEvalInput() {
        let inputs = ["*.*", "com", "127.0.0.1", "localhost", "apple.com", "icloud.com", "", "exa mple.com", "a.com; rm x",
                      String(repeating: "a", count: 300) + ".com"]
        for text in inputs { #expect(refusal(text) != nil, "\(text.prefix(40)) was accepted") }
    }

    /// Site names with the answer each must get. The extension is tested on the same file.
    struct Names: Decodable { let refused: [String: [String]], accepted: [String: String] }
    static let names = try! JSONDecoder().decode(Names.self, from: Data(contentsOf: Project.root.appending(path: "Tests/Fixtures/names.json")))
    static let refused: [(Refusal, [String])] = names.refused.map { (Refusal(rawValue: $0.key)!, $0.value) }

    @Test func R109_acceptedNames() { for (typed, stored) in Self.names.accepted { #expect(domain(typed) == stored, "\(typed)") } }

    @Test func R109_reasonIsExact() {
        for (reason, inputs) in Self.refused { for text in inputs { #expect(refusal(text) == reason, "\(text.debugDescription)") } }
    }

    @Test func R109_lookalikeLetters() {
        for text in ["red\u{212A}.com", "\u{FF58}.com", "x\u{200B}.com", "x.com\u{200B}"] { #expect(refusal(text) == .malformed) }
    }

    @Test(arguments: ["pineapple.com", "notapple.com", "apple.com.example.org", "acme.com"])
    func R109_protectedMatchesWholeLabels(_ text: String) { #expect(domain(text) == text) }

    @Test(arguments: ["example.com", "bbc.co.uk", "news.example.com", "9gag.com", "a-b.com", "example.museum", "xn--bcher-kva.de", "id.me"])
    func R109_acceptsOrdinaryNames(_ text: String) { #expect(domain(text) == text) }

    @Test(arguments: ["Example.COM", "example.com.", "www.example.com"])
    func R109_storesOneForm(_ text: String) { #expect(domain(text) == "example.com") }

    @Test func R109_lengthLimits() throws {
        let label = String(repeating: "a", count: 59) + "."
        let longest = label + label + label + label + "bbbbb.com"
        #expect(longest.utf8.count == 249); #expect(domain(longest) == longest)
        #expect(try Site(longest).hosts.allSatisfy { $0.utf8.count <= 253 })
        #expect(refusal(label + label + label + label + "bbbbbb.com") == .malformed)
    }

    @Test func R109_ownSiteNames() throws { #expect(try Site("example.com").hosts == ["example.com", "www.example.com"]) }

    @Test func R109_acceptedIsStable() throws {
        for text in ["Example.COM", "www.example.com", "twitter.com", "bbc.co.uk", "www.www.example.com", "xn--bcher-kva.de"] {
            let site = try Site(text)
            #expect(try Site(site.domain) == site, "\(text)")
        }
    }

    @Test func R109_fuzzNeverUnsafe() throws {
        var random = SeededRandom(seed: 109)
        let alphabet = Array("abcxz019.-.-*:/ @#\n\r\0\u{7F}WwCcOoMm".utf8) + [0xC3, 0xA9, 0xE2]
        var acceptedCount = 0
        for _ in 0..<100_000 {
            let bytes = (0..<Int.random(in: 0...14, using: &random)).map { _ in alphabet.randomElement(using: &random)! }
            guard let site = try? Site(String(decoding: bytes, as: UTF8.self)) else { continue }
            acceptedCount += 1
            #expect(site.hosts.allSatisfy { host in
                host.utf8.count <= 253 && host.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 }
            })
            #expect(try Site(site.domain) == site)
        }
        #expect(acceptedCount > 100)
    }
}

@Suite struct SitePackRules {
    @Test func R103_packsMatchBrief() throws {
        let brief: [String: [String]] = [
            "x.com": ["x.com", "www.x.com", "mobile.x.com", "api.x.com", "twitter.com", "www.twitter.com", "mobile.twitter.com", "api.twitter.com"],
            "reddit.com": ["reddit.com", "www.reddit.com", "old.reddit.com", "new.reddit.com", "np.reddit.com", "sh.reddit.com",
                           "oauth.reddit.com", "gql.reddit.com"],
            "linkedin.com": ["linkedin.com", "www.linkedin.com", "m.linkedin.com"],
        ]
        #expect(Site.packs.count == 3)
        for (site, names) in brief { #expect(try Site(site).hosts.sorted() == names.sorted()) }
        let all = Site.defaults.flatMap(\.hosts)
        #expect(all.count == 19); #expect(Set(all).count == 19)
    }

    @Test func R103_defaultList() {
        #expect(Site.defaults.map(\.domain) == ["x.com", "reddit.com", "linkedin.com"])
        #expect(Site.defaults.map(\.displayName) == ["X", "Reddit", "LinkedIn"])
        #expect(Site.defaults.flatMap(\.roots) == ["x.com", "twitter.com", "reddit.com", "linkedin.com"])
    }

    @Test func R109_packsPassTheRules() throws {
        for pack in Site.packs { for host in pack.hosts { #expect(try Site(host).domain == pack.hosts[0]) } }
    }

    @Test func R103_packNameMeansWholePack() {
        #expect(domain("twitter.com") == "x.com"); #expect(domain("mobile.x.com") == "x.com")
        #expect(domain("old.reddit.com") == "reddit.com"); #expect(domain("m.linkedin.com") == "linkedin.com")
    }

    @Test func R103_subdomainOfAPack() throws {
        let site = try Site("uk.linkedin.com")
        #expect(site.pack == nil); #expect(site.hosts == ["uk.linkedin.com", "www.uk.linkedin.com"])
    }

    @Test func R103_shortLinksAndMediaStayOut() {
        let all = Set(Site.defaults.flatMap(\.hosts))
        for name in ["t.co", "lnkd.in", "platform.twitter.com", "pbs.twimg.com", "video.twimg.com", "i.redd.it", "v.redd.it", "media.licdn.com"] {
            #expect(!all.contains(name))
        }
    }

    @Test(arguments: ["netflix.com", "www.netflix.com", "notreddit.com", "reddit.com.example.org", "web.archive.org", "www.google.com", "t.co", "com", ""])
    func R206_similarNamesDoNotMatch(_ host: String) { #expect(!Site.defaults.contains { $0.covers(host) }) }

    /// The parsing here is Apple's. The same cases run on the extension's own rule in chunk 5.
    @Test func R206_onlyHostnameCounts() throws {
        struct Cases: Decodable { let blocked: [String: String]; let allowed: [String] }
        let cases = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: Project.root.appending(path: "Tests/Fixtures/match.json")))
        func match(_ address: String) throws -> String? {
            let host = try #require(URLComponents(string: address)).host ?? ""
            return Site.defaults.first { $0.covers(host) }?.domain
        }
        for (address, site) in cases.blocked { #expect(try match(address) == site, "\(address)") }
        for address in cases.allowed { #expect(try match(address) == nil, "\(address)") }
    }
}
