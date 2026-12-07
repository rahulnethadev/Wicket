import Foundation

// MARK: - Home feed (/api/home)

struct HomeResponse: Decodable, Sendable {
    let matches: [HomeMatchWrapper]?
}

struct HomeMatchWrapper: Decodable, Sendable {
    let match: HomeMatch
}

struct HomeMatch: Decodable, Sendable, Identifiable {
    let matchInfo: MatchInfo
    let matchScore: MatchScore?

    var id: Int { matchInfo.matchId }
}

struct MatchInfo: Decodable, Sendable {
    let matchId: Int
    let seriesName: String?
    let matchDesc: String?
    let matchFormat: String?
    let startDate: FlexibleInt?
    let endDate: FlexibleInt?
    let state: String?
    let status: String?
    let shortStatus: String?
    let team1: Team
    let team2: Team
    let venueInfo: Venue?
    let currBatTeamId: Int?

    var isLive: Bool {
        let s = (state ?? "").lowercased()
        return s == "in progress" || s == "innings break" || s == "tea" || s == "lunch"
            || s == "drink" || s == "stumps" || s == "rain" || s == "delay"
    }

    var isUpcoming: Bool {
        let s = (state ?? "").lowercased()
        return s == "preview" || s == "upcoming" || s == "toss"
    }

    var endDateValue: Date? {
        endDate.map { Date(timeIntervalSince1970: TimeInterval($0.value) / 1000) }
    }

    var startDateValue: Date? {
        startDate.map { Date(timeIntervalSince1970: TimeInterval($0.value) / 1000) }
    }
}

/// A number Cricbuzz sometimes sends as a string ("1796383800000").
struct FlexibleInt: Decodable, Sendable {
    let value: Int64

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Int64.self) {
            value = n
        } else if let s = try? c.decode(String.self), let n = Int64(s) {
            value = n
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a number")
        }
    }
}

struct Team: Decodable, Sendable {
    let teamId: Int
    let teamName: String
    let teamSName: String
    let imageId: Int?
}

struct Venue: Decodable, Sendable {
    let ground: String?
    let city: String?
}

struct MatchScore: Decodable, Sendable {
    let team1Score: TeamScore?
    let team2Score: TeamScore?
}

struct TeamScore: Decodable, Sendable {
    let inngs1: Innings?
    let inngs2: Innings?

    var all: [Innings] { [inngs1, inngs2].compactMap { $0 } }
}

struct Innings: Decodable, Sendable {
    let runs: Int?
    let wickets: Int?
    let overs: Double?
    let isDeclared: Bool?
}

// MARK: - Match centre (/api/mcenter/comm/{id})

struct MatchCentre: Decodable, Sendable {
    let matchHeader: MatchHeader?
    let miniscore: Miniscore?
    let matchCommentary: [String: Commentary]?
    let winProbability: WinProbability?

    var recentCommentary: [Commentary] {
        (matchCommentary?.values.map { $0 } ?? [])
            .filter { !($0.commText ?? "").isEmpty }
            .sorted { ($0.timestamp ?? 0) > ($1.timestamp ?? 0) }
    }
}

struct WinProbability: Decodable, Sendable {
    struct Side: Decodable, Sendable {
        let shortName: String?
        let percent: Double?
    }
    let team1: Side?
    let team2: Side?
    let drawTiePercent: Double?
}

struct MatchHeader: Decodable, Sendable {
    let matchId: Int
    let matchStartTimestamp: FlexibleInt?
    let matchCompleteTimestamp: FlexibleInt?

    var startDate: Date? {
        matchStartTimestamp.map { Date(timeIntervalSince1970: TimeInterval($0.value) / 1000) }
    }
    var completeDate: Date? {
        matchCompleteTimestamp.map { Date(timeIntervalSince1970: TimeInterval($0.value) / 1000) }
    }
    let matchDescription: String?
    let matchFormat: String?
    let state: String?
    let status: String?
    let seriesName: String?
    let team1: HeaderTeam?
    let team2: HeaderTeam?
    let tossResults: TossResults?
    let venue: HeaderVenue?
}

struct HeaderTeam: Decodable, Sendable {
    let id: Int
    let name: String?
    let shortName: String?
}

struct TossResults: Decodable, Sendable {
    let tossWinnerName: String?
    let decision: String?
}

struct HeaderVenue: Decodable, Sendable {
    let name: String?
    let city: String?
}

struct Miniscore: Decodable, Sendable {
    let batTeam: BatTeam?
    let status: String?
    let batsmanStriker: Batter?
    let batsmanNonStriker: Batter?
    let bowlerStriker: Bowler?
    let bowlerNonStriker: Bowler?
    let overs: Double?
    let target: Int?
    let partnerShip: Partnership?
    let currentRunRate: Double?
    let requiredRunRate: Double?
    let lastWicket: String?
    let recentOvsStats: String?
    let matchScoreDetails: MatchScoreDetails?
    let latestPerformance: [RecentPerformance]?
    let matchUdrs: DRS?
}

struct RecentPerformance: Decodable, Sendable {
    let runs: Int?
    let wkts: Int?
    let label: String?
}

struct DRS: Decodable, Sendable {
    let team1Id: Int?
    let team1Remaining: Int?
    let team2Id: Int?
    let team2Remaining: Int?
}

struct BatTeam: Decodable, Sendable {
    let teamId: Int?
    let teamScore: Int?
    let teamWkts: Int?
}

struct Batter: Decodable, Sendable {
    let id: Int?
    let name: String?
    let runs: Int?
    let balls: Int?
    let fours: Int?
    let sixes: Int?
    let strikeRate: String?
}

struct Bowler: Decodable, Sendable {
    let id: Int?
    let name: String?
    let overs: Double?
    let maidens: Int?
    let runs: Int?
    let wickets: Int?
    let economy: Double?
}

struct Partnership: Decodable, Sendable {
    let balls: Int?
    let runs: Int?
}

struct MatchScoreDetails: Decodable, Sendable {
    let inningsScoreList: [InningsScore]?
    let customStatus: String?
    let state: String?
}

struct InningsScore: Decodable, Sendable {
    let inningsId: Int
    let batTeamId: Int?
    let batTeamName: String?
    let score: Int?
    let wickets: Int?
    let overs: Double?
    let isDeclared: Bool?
}

struct Commentary: Decodable, Sendable, Identifiable {
    let commText: String?
    let ballMetric: Double?
    let timestamp: Int64?
    let event: [String]?
    let overSeparator: OverSeparator?

    var id: Int64 { timestamp ?? 0 }

    var isWicket: Bool { event?.contains { $0.uppercased() == "WICKET" } ?? false }
    var isBoundary: Bool {
        event?.contains { ["FOUR", "SIX"].contains($0.uppercased()) } ?? false
    }
}

struct OverSeparator: Decodable, Sendable {
    struct TeamObj: Decodable, Sendable { let teamScore: String? }
    let overNumber: Double?
    let overSummary: String?
    let overRuns: Int?
    let batTeamObj: TeamObj?

    /// Runs on the board after this over ("178-6" → 178).
    var scoreAfter: Int? {
        batTeamObj?.teamScore?.split(separator: "-").first.flatMap { Int($0) }
    }
}

extension MatchCentre {
    /// Most recent completed over, from the commentary feed.
    var lastCompletedOver: OverSeparator? { completedOvers.first }

    /// Completed overs in the commentary feed, newest first.
    var completedOvers: [OverSeparator] {
        (matchCommentary?.values.map { $0 } ?? [])
            .filter { $0.overSeparator != nil }
            .sorted { ($0.timestamp ?? 0) > ($1.timestamp ?? 0) }
            .compactMap(\.overSeparator)
    }
}

// MARK: - Formatting helpers

enum Fmt {
    /// Cricbuzz sometimes reports a completed over as "49.6"; show it as "50".
    static func overs(_ o: Double?) -> String {
        guard let o else { return "" }
        var whole = Int(o)
        var balls = Int(((o - Double(whole)) * 10).rounded())
        if balls >= 6 { whole += 1; balls = 0 }
        return balls == 0 ? "\(whole)" : "\(whole).\(balls)"
    }

    static func score(runs: Int?, wickets: Int?, declared: Bool? = false) -> String {
        let r = runs ?? 0
        var s = (wickets ?? 0) >= 10 ? "\(r)" : "\(r)/\(wickets ?? 0)"
        if declared == true { s += "d" }
        return s
    }

    /// Ball number as Cricbuzz writes it (32.6 stays 32.6).
    static func ball(_ b: Double?) -> String {
        guard let b, b > 0 else { return "" }
        return String(format: "%.1f", b)
    }

    static func decimal(_ d: Double?) -> String {
        guard let d else { return "-" }
        return String(format: "%.2f", d)
    }
}
