import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// SHARE LINKS — the website's addresses for a run, the texts that go with a
// shared card, and the names of the files the app writes for sharing. Pure
// logic, Foundation only: the same URLs and words as the Android and Windows
// apps ("PC" there, "Mac" here on a Mac, where phones say "phone").
// ─────────────────────────────────────────────────────────────────────────────

enum ShareLinks {
    static let site = "https://thermohammer.gtgroup.dev"
    static let playStore = "https://play.google.com/store/apps/details?id=com.granturismo.thermohammer"
    static let appStore = "https://apps.apple.com/app/thermohammer/id6791439615"

    /// A benchmark run's page; the site's front page while the run has no leaderboard id (never a broken link).
    static func run(_ serverId: Int?) -> String { serverId.map { "\(site)/run/\($0)/" } ?? "\(site)/" }
    /// A stress run's page, or the front page.
    static func stress(_ serverId: Int?) -> String { serverId.map { "\(site)/stress/\($0)/" } ?? "\(site)/" }
    /// The verified health certificate of a submitted benchmark run.
    static func certificate(_ serverId: Int) -> String { "\(site)/cert/\(serverId)/" }

    /// How a link is printed on an image: "thermohammer.gtgroup.dev/run/123" — no scheme, no trailing slash.
    static func display(_ url: String) -> String {
        var s = url
        for scheme in ["https://", "http://"] where s.hasPrefix(scheme) { s = String(s.dropFirst(scheme.count)) }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    /// "My iPhone 17 Pro scored 31,245 on the ThermoHammer benchmark. Can your phone beat it? …" — `total` already
    /// formatted the way the app shows it; `mine` false for a leaderboard run that isn't this device's.
    /// `rank`: the run's place on the leaderboard when it was just submitted (the share right after SEE WHERE IT RANKS).
    /// `highlight`: the submit's best line about the run, as the server words it inside a sentence ("the 3rd fastest
    /// iPhone tested") — it says more than a rank, so it takes the rank's place.
    static func benchmarkText(device: String, total: String, url: String, mine: Bool, noun: String, rank: Int? = nil,
                              highlight: String? = nil) -> String {
        guard mine else { return "\(device) scored \(total) on ThermoHammer. Can your \(noun) beat it? \(url)" }
        let about = highlight.flatMap { $0.isEmpty ? nil : " — \($0)" } ?? rankText(rank)
        return "My \(device) scored \(total) on the ThermoHammer benchmark\(about). Can your \(noun) beat it? \(url)"
    }

    /// SEND IT BACK after answering a challenge: "My iPhone 17 Pro beat the Pixel 9 on ThermoHammer: 31,245 to 28,001. …"
    /// `won`: the duel's verdict for this run (nil a tie, within 1 %); `mine` and `theirs` the two totals as the app
    /// shows them; `url` this run's own page, where whoever opens it can answer in turn.
    static func duelText(device: String, opponent: String, mine: String, theirs: String, won: Bool?, url: String, noun: String) -> String {
        let score = "on ThermoHammer: \(mine) to \(theirs)."
        switch won {
        case true?: return "My \(device) beat the \(opponent) \(score) Can your \(noun) beat it? \(url)"
        case false?: return "My \(device) took on the \(opponent) \(score) Can your \(noun) beat us both? \(url)"
        case nil: return "My \(device) tied with the \(opponent) \(score) Can your \(noun) beat us both? \(url)"
        }
    }

    /// " — #7 on the leaderboard", or nothing without a rank.
    static func rankText(_ rank: Int?) -> String { rank.map { $0 > 0 ? " — #\($0) on the leaderboard" : "" } ?? "" }

    /// "My iPhone 17 Pro kept 87% of its speed through a 5-minute ThermoHammer stress test. …" — capacity rounded.
    static func stressText(device: String, capacity: Double, minutes: Int, url: String, mine: Bool, noun: String) -> String {
        let kept = "kept \(Int(capacity.rounded()))% of its speed through a \(minutes)-minute ThermoHammer stress test."
        return mine ? "My \(device) \(kept) Can your \(noun) do better? \(url)" : "\(device) \(kept) \(url)"
    }

    static func certificateText(device: String, url: String) -> String { "Health certificate for my \(device): \(url)" }

    /// The share image's footer: "Can your phone beat 82,380?" (`total` as the app shows it); a stress run's, without
    /// a total: "Can your phone do better?"
    static func challengeLine(noun: String, total: String?) -> String {
        total.map { "Can your \(noun) beat \($0)?" } ?? "Can your \(noun) do better?"
    }

    /// "iPhone 17 Pro" → "iphone-17-pro": lowercase letters and digits, everything else one dash.
    static func slug(_ device: String) -> String {
        var out = "", dash = false
        for ch in device.lowercased() {
            if ch.isASCII && (ch.isLetter || ch.isNumber) { out.append(ch); dash = false }
            else if !dash && !out.isEmpty { out.append("-"); dash = true }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out.isEmpty ? "device" : out
    }

    /// "20261112-1530" (local time, Gregorian, whatever the phone's calendar).
    static func fileStamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyyMMdd-HHmm"
        return f.string(from: date)
    }

    /// thermohammer-{benchmark|stress}-{device slug}-{yyyyMMdd-HHmm}.csv
    static func csvFileName(stress: Bool, device: String, date: Date) -> String {
        "thermohammer-\(stress ? "stress" : "benchmark")-\(slug(device))-\(fileStamp(date)).csv"
    }

    /// thermohammer-{run|stress}-{id or timestamp}.png
    static func imageFileName(stress: Bool, serverId: Int?, date: Date) -> String {
        "thermohammer-\(stress ? "stress" : "run")-\(serverId.map(String.init) ?? String(Int(date.timeIntervalSince1970))).png"
    }

    /// "12 Nov 2026" on every card, in English like the rest of it.
    static func cardDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: date)
    }
}
