import Foundation

/// Decides when Wicket should move the menu bar to a different match on its own.
enum AutoSelect {
    enum Decision: Equatable {
        case keep
        case select(Int)
        case clear
    }

    /// How long a finished match stays in the menu bar after its result
    /// (or after you picked it, if you picked it later).
    static let finishedGrace: TimeInterval = 60 * 60

    struct Input {
        var selectedId: Int?
        /// When the current match was chosen, by you or automatically.
        var selectedAt: Date?
        /// Latest detail for the selected match, if loaded.
        var header: MatchHeader?
        var matches: [HomeMatch]
        var favourite: FavouriteTeam?
        /// Live matches already switched to once (so switching away sticks).
        var alreadySwitched: Set<Int>
        var now: Date
    }

    static func decide(_ i: Input) -> Decision {
        let current = i.matches.first { $0.id == i.selectedId }
        let headerForSelection = i.header?.matchId == i.selectedId ? i.header : nil
        let currentIsLive = headerForSelection.map { ScoreStore.isLiveState($0.state) }
            ?? current?.matchInfo.isLive ?? false

        // 1. Favourite team is playing: go there (once), unless you're watching another live match.
        if let fav = i.favourite,
           let live = i.matches.first(where: { $0.matchInfo.isLive && plays(fav, $0) }),
           live.id != i.selectedId, !i.alreadySwitched.contains(live.id), !currentIsLive {
            return .select(live.id)
        }

        // 2. The shown match finished over an hour ago: back to the starting state (ball icon).
        guard i.selectedId != nil, isFinished(headerForSelection, current) else { return .keep }

        let finishedAt = headerForSelection?.completeDate ?? current?.matchInfo.endDateValue
        let reference = [finishedAt, i.selectedAt].compactMap { $0 }.max() ?? .distantPast
        return i.now.timeIntervalSince(reference) > finishedGrace ? .clear : .keep
    }

    private static func plays(_ team: FavouriteTeam, _ m: HomeMatch) -> Bool {
        m.matchInfo.team1.teamId == team.id || m.matchInfo.team2.teamId == team.id
    }

    /// Finished = result, abandoned or no result. Unknown state counts as not finished.
    private static func isFinished(_ header: MatchHeader?, _ match: HomeMatch?) -> Bool {
        if let state = header?.state?.lowercased() {
            return state == "complete" || state == "abandon" || state.contains("no result")
        }
        if let info = match?.matchInfo {
            return !info.isLive && !info.isUpcoming
        }
        return false
    }
}
