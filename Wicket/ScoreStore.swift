import Foundation
import Observation

enum CricbuzzAPI {
    static let base = URL(string: "https://www.cricbuzz.com")!

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 15
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
        ]
        return URLSession(configuration: config)
    }()

    private static func data(_ path: String) async throws -> Data {
        let (data, response) = try await session.data(from: base.appending(path: path))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }

    static func fetch<T: Decodable>(_ path: String, as: T.Type) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await data(path))
    }

    /// The handful of matches Cricbuzz features on its homepage.
    static func featuredMatches() async throws -> [HomeMatch] {
        try await fetch("api/home", as: HomeResponse.self).matches?.map(\.match) ?? []
    }

    /// Every match on the live-scores page. That page has no JSON endpoint, so the match
    /// objects are pulled out of the data the page embeds for itself.
    static func allMatches() async throws -> [HomeMatch] {
        let html = String(decoding: try await data("cricket-match/live-scores"), as: UTF8.self)
        return MatchListScraper.matches(in: html)
    }

    static func matchCentre(id: Int) async throws -> MatchCentre {
        try await fetch("api/mcenter/comm/\(id)", as: MatchCentre.self)
    }

    static func webURL(matchId: Int) -> URL {
        base.appending(path: "live-cricket-scores/\(matchId)")
    }
}

enum MenuBarStyle: String, CaseIterable, Identifiable {
    case score, scoreAndNeed, scoreAndStriker
    var id: Self { self }

    var label: String {
        switch self {
        case .score: "Score only"
        case .scoreAndNeed: "Score + runs needed"
        case .scoreAndStriker: "Score + striker"
        }
    }
}

@MainActor
@Observable
final class ScoreStore {
    private(set) var matches: [HomeMatch] = []
    private(set) var centre: MatchCentre?
    private(set) var lastError: String?
    private(set) var lastUpdated: Date?
    /// Last time data for what's shown in the menu bar actually arrived.
    private(set) var lastSuccess: Date?
    private(set) var isLoading = false
    /// Short prefix shown in the menu bar after a wicket, milestone or result.
    private(set) var flash: String?
    /// Latest event for the open panel to highlight briefly (independent of the bell).
    private(set) var highlight: MatchAlert.Kind?
    private var highlightTask: Task<Void, Never>?

    // MARK: Settings

    var alertsEnabled: Bool = UserDefaults.standard.object(forKey: "alertsEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(alertsEnabled, forKey: "alertsEnabled")
            if alertsEnabled { Notifier.shared.requestPermission() }
        }
    }

    var menuBarStyle: MenuBarStyle =
        MenuBarStyle(rawValue: UserDefaults.standard.string(forKey: "menuBarStyle") ?? "") ?? .scoreAndNeed {
        didSet { UserDefaults.standard.set(menuBarStyle.rawValue, forKey: "menuBarStyle") }
    }

    /// Favourite team: when it starts playing, Wicket switches to that match.
    var favouriteTeam: FavouriteTeam? = FavouriteTeam.load() {
        didSet {
            favouriteTeam.save()
            autoSwitched.removeAll()
            autoAdvance()
        }
    }

    var selectedMatchId: Int? {
        didSet {
            UserDefaults.standard.set(selectedMatchId, forKey: "selectedMatchId")
            if oldValue != selectedMatchId {
                selectedAt = .now
                UserDefaults.standard.set(selectedAt, forKey: "selectedAt")
                centre = nil
                Task { await refresh() }
            }
        }
    }

    private var pollTask: Task<Void, Never>?
    private var flashTask: Task<Void, Never>?
    private var lastListFetch: Date?
    private var autoSwitched: Set<Int> = []
    /// When the current match was chosen; a finished match stays at least 6 h after this.
    private var selectedAt: Date? = UserDefaults.standard.object(forKey: "selectedAt") as? Date

    init() {
        selectedMatchId = UserDefaults.standard.object(forKey: "selectedMatchId") as? Int
        if alertsEnabled { Notifier.shared.requestPermission() }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: self?.nextInterval ?? .seconds(60))
            }
        }
    }

    /// Refresh fast while your match is live, slower when other matches are live, rarely otherwise.
    var nextInterval: Duration {
        if let h = centre?.matchHeader, h.matchId == selectedMatchId, Self.isLiveState(h.state) {
            return .seconds(10)
        }
        if matches.contains(where: { $0.matchInfo.isLive }) { return .seconds(30) }
        return .seconds(120)
    }

    static func isLiveState(_ state: String?) -> Bool {
        !["complete", "preview", "upcoming", "abandon", "toss", ""].contains((state ?? "").lowercased())
    }

    var selectedHomeMatch: HomeMatch? {
        matches.first { $0.id == selectedMatchId }
    }

    /// True when the data behind the menu bar hasn't updated for a good while.
    var isStale: Bool {
        guard selectedMatchId != nil, let lastSuccess else { return lastError != nil && selectedMatchId != nil }
        let limit = max(90, 3 * Double(nextInterval.components.seconds))
        return Date.now.timeIntervalSince(lastSuccess) > limit
    }

    /// Logo image for a team, looked up from the match list (the match feed itself has none).
    func imageId(forTeam id: Int?) -> Int? {
        guard let id else { return nil }
        for m in matches {
            if m.matchInfo.team1.teamId == id { return m.matchInfo.team1.imageId }
            if m.matchInfo.team2.teamId == id { return m.matchInfo.team2.imageId }
        }
        return nil
    }

    /// Teams in the current match list, for the favourite-team picker.
    var knownTeams: [FavouriteTeam] {
        var seen: [Int: FavouriteTeam] = [:]
        for m in matches {
            for t in [m.matchInfo.team1, m.matchInfo.team2] {
                seen[t.teamId] = FavouriteTeam(id: t.teamId, name: t.teamName)
            }
        }
        if let favouriteTeam { seen[favouriteTeam.id] = favouriteTeam }
        return seen.values.sorted { $0.name < $1.name }
    }

    // MARK: Refresh

    func refresh(force: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let id = selectedMatchId
        // The full list is a ~300 KB page: reload it at most once a minute.
        let wantList = force || matches.isEmpty
            || (lastListFetch.map { Date.now.timeIntervalSince($0) > 60 } ?? true)

        async let list = wantList ? Self.loadMatches() : nil
        async let detail = Self.loadCentre(id)

        var listOK = !wantList
        if let newMatches = await list {
            matches = newMatches
            lastListFetch = .now
            listOK = true
        }

        var detailOK = false
        do {
            if let d = try await detail, d.matchHeader?.matchId == selectedMatchId {
                let alerts = AlertDetector.alerts(from: centre, to: d)
                centre = d
                detailOK = true
                if !alerts.isEmpty {
                    highlightEvent(alerts)
                    if alertsEnabled { announce(alerts) }
                }
            }
        } catch {}

        if selectedMatchId != nil ? detailOK : listOK {
            lastSuccess = .now
            lastError = nil
        } else {
            lastError = selectedMatchId != nil ? "Couldn't load match" : "Couldn't load matches"
        }
        lastUpdated = .now
        autoAdvance()
    }

    /// Full list first; the homepage feed if that page can't be read.
    private static func loadMatches() async -> [HomeMatch]? {
        let featured = try? await CricbuzzAPI.featuredMatches()
        let all = try? await CricbuzzAPI.allMatches()
        guard featured != nil || all != nil else { return nil }
        // Featured matches lead; then everything else, without duplicates.
        var seen = Set<Int>()
        return ((featured ?? []) + (all ?? [])).filter { seen.insert($0.id).inserted }
    }

    private nonisolated static func loadCentre(_ id: Int?) async throws -> MatchCentre? {
        guard let id else { return nil }
        return try await CricbuzzAPI.matchCentre(id: id)
    }

    /// Moves to the favourite team's live match, or off a match that finished a while ago.
    private func autoAdvance() {
        let decision = AutoSelect.decide(.init(
            selectedId: selectedMatchId,
            selectedAt: selectedAt,
            header: centre?.matchHeader,
            matches: matches,
            favourite: favouriteTeam,
            alreadySwitched: autoSwitched,
            now: .now))
        switch decision {
        case .keep:
            break
        case .select(let id):
            autoSwitched.insert(id)
            selectedMatchId = id
        case .clear:
            selectedMatchId = nil
        }
    }

    private func highlightEvent(_ alerts: [MatchAlert]) {
        highlight = alerts.first { $0.kind == .wicket }?.kind ?? alerts[0].kind
        highlightTask?.cancel()
        highlightTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.highlight = nil
        }
    }

    private func announce(_ alerts: [MatchAlert]) {
        for a in alerts { Notifier.shared.post(a) }
        // Wicket beats a milestone for the menu bar prefix.
        flash = (alerts.first { $0.kind == .wicket } ?? alerts[0]).flash
        flashTask?.cancel()
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.flash = nil
        }
    }

    // MARK: Menu bar text

    var menuBarTitle: String? {
        guard let id = selectedMatchId else { return nil }

        if let centre, centre.matchHeader?.matchId == id {
            let title = Self.title(from: centre, style: menuBarStyle)
            return flash.map { "\($0) · \(title)" } ?? title
        }
        if let m = matches.first(where: { $0.id == id }) {
            return Self.title(from: m)
        }
        return "Loading…"
    }

    static func title(from c: MatchCentre, style: MenuBarStyle) -> String {
        guard let h = c.matchHeader else { return "—" }
        let t1 = h.team1?.shortName ?? "T1"
        let t2 = h.team2?.shortName ?? "T2"
        let innings = c.miniscore?.matchScoreDetails?.inningsScoreList ?? []

        guard let current = innings.max(by: { $0.inningsId < $1.inningsId }) else {
            if let start = h.startDate, start > .now { return "\(t1) v \(t2) · \(startText(start))" }
            return "\(t1) v \(t2)"
        }
        let state = (h.state ?? "").lowercased()
        if state == "complete" || state == "abandon" {
            return "\(trophy(h.status))\(t1) v \(t2) · \(shorten(h.status))"
        }

        var parts = ["\(current.batTeamName ?? "") \(Fmt.score(runs: current.score, wickets: current.wickets)) (\(Fmt.overs(current.overs)))"]
        switch style {
        case .score:
            break
        case .scoreAndNeed:
            if let ms = c.miniscore, let target = ms.target, target > 0, let s = current.score {
                parts.append("need \(max(target - s, 0))")
            } else if let other = innings.last(where: { $0.batTeamId != current.batTeamId }) {
                parts.append("\(other.batTeamName ?? "") \(Fmt.score(runs: other.score, wickets: other.wickets))")
            }
        case .scoreAndStriker:
            if let b = c.miniscore?.batsmanStriker, let name = b.name, !name.isEmpty {
                parts.append("\(shortName(name)) \(b.runs ?? 0)*")
            }
        }
        return parts.joined(separator: " · ")
    }

    private static func title(from m: HomeMatch) -> String {
        let i = m.matchInfo
        if i.isUpcoming {
            let teams = "\(i.team1.teamSName) v \(i.team2.teamSName)"
            if let start = i.startDateValue, start > .now { return "\(teams) · \(startText(start))" }
            return teams
        }
        if !i.isLive {
            return "\(trophy(i.status))\(i.team1.teamSName) v \(i.team2.teamSName) · \(shorten(i.shortStatus ?? i.status))"
        }

        let battingFirst = i.currBatTeamId == i.team2.teamId
        let bat = battingFirst ? (i.team2, m.matchScore?.team2Score) : (i.team1, m.matchScore?.team1Score)
        guard let inn = bat.1?.all.last else { return "\(i.team1.teamSName) v \(i.team2.teamSName)" }
        return "\(bat.0.teamSName) \(Fmt.score(runs: inn.runs, wickets: inn.wickets)) (\(Fmt.overs(inn.overs)))"
    }

    /// "2:30 PM" today, "Tue 2:30 PM" this week, "12 Dec" further out.
    static func startText(_ d: Date, now: Date = .now) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        let cal = Calendar.current
        if cal.isDate(d, inSameDayAs: now) { return time }
        if d.timeIntervalSince(now) < 6 * 24 * 3600 {
            return "\(d.formatted(.dateTime.weekday(.abbreviated))) \(time)"
        }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }

    /// "🏆 " when the status names a winner; nothing for abandoned or no-result matches.
    private static func trophy(_ status: String?) -> String {
        (status ?? "").lowercased().contains(" won") ? "🏆 " : ""
    }

    /// "Najmul Hossain Shanto" → "Shanto"
    private static func shortName(_ name: String) -> String {
        name.split(separator: " ").last.map(String.init) ?? name
    }

    private static func shorten(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "" }
        return s.count > 28 ? String(s.prefix(27)) + "…" : s
    }
}

// MARK: - Favourite team

struct FavouriteTeam: Hashable, Identifiable {
    let id: Int
    let name: String

    static func load() -> FavouriteTeam? {
        let d = UserDefaults.standard
        guard let id = d.object(forKey: "favouriteTeamId") as? Int,
              let name = d.string(forKey: "favouriteTeamName") else { return nil }
        return FavouriteTeam(id: id, name: name)
    }
}

extension Optional where Wrapped == FavouriteTeam {
    func save() {
        let d = UserDefaults.standard
        d.set(self?.id, forKey: "favouriteTeamId")
        d.set(self?.name, forKey: "favouriteTeamName")
    }
}

// MARK: - Live-scores page reader

enum MatchListScraper {
    /// Pulls every `{"matchInfo": …}` object out of the page's embedded Next.js data.
    static func matches(in html: String) -> [HomeMatch] {
        let text = embeddedText(html)
        let decoder = JSONDecoder()
        var result: [HomeMatch] = []
        var seen = Set<Int>()
        var search = text.startIndex
        while let r = text.range(of: #"{"matchInfo":"#, range: search..<text.endIndex) {
            search = r.upperBound
            guard let end = objectEnd(in: text, from: r.lowerBound),
                  let m = try? decoder.decode(HomeMatch.self, from: Data(text[r.lowerBound...end].utf8)),
                  seen.insert(m.id).inserted
            else { continue }
            result.append(m)
        }
        return result
    }

    /// Joins the `self.__next_f.push([1,"…"])` string chunks and unescapes them.
    private static func embeddedText(_ html: String) -> String {
        let pattern = #"self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return "" }
        let ns = html as NSString
        var out = ""
        for match in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: match.range(at: 1))
            if let s = try? JSONDecoder().decode(String.self, from: Data("\"\(raw)\"".utf8)) {
                out += s
            }
        }
        return out
    }

    /// Index of the `}` closing the object that starts at `start`, skipping braces inside strings.
    private static func objectEnd(in text: String, from start: String.Index) -> String.Index? {
        var depth = 0
        var inString = false
        var escaped = false
        var i = start
        while i < text.endIndex {
            let ch = text[i]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else if ch == "\"" {
                inString = true
            } else if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 { return i }
            }
            i = text.index(after: i)
        }
        return nil
    }
}
