import Foundation
import UserNotifications

/// Something worth telling the user about, found by comparing two refreshes of the same match.
struct MatchAlert: Equatable {
    enum Kind { case wicket, milestone, result }
    let kind: Kind
    let title: String
    let body: String
    /// Short prefix for the menu bar text, e.g. "WICKET".
    let flash: String
}

enum AlertDetector {
    /// Compares the previous and latest data for one match. Returns nothing on the first load
    /// or when the match changed, so switching matches never fires stale alerts.
    static func alerts(from old: MatchCentre?, to new: MatchCentre) -> [MatchAlert] {
        guard let old, let id = new.matchHeader?.matchId, old.matchHeader?.matchId == id else { return [] }
        var out: [MatchAlert] = []
        let header = new.matchHeader
        let match = "\(header?.team1?.shortName ?? "") v \(header?.team2?.shortName ?? "")"

        // Result
        let wasDone = (old.matchHeader?.state ?? "").lowercased() == "complete"
        let isDone = (header?.state ?? "").lowercased() == "complete"
        if !wasDone, isDone {
            out.append(MatchAlert(kind: .result, title: "Result · \(match)",
                                  body: header?.status ?? "Match over", flash: "RESULT"))
            return out
        }

        // Wicket: same innings, more wickets than before
        let newInnings = new.miniscore?.matchScoreDetails?.inningsScoreList ?? []
        let oldInnings = old.miniscore?.matchScoreDetails?.inningsScoreList ?? []
        if let cur = newInnings.max(by: { $0.inningsId < $1.inningsId }),
           let prev = oldInnings.first(where: { $0.inningsId == cur.inningsId }),
           (cur.wickets ?? 0) > (prev.wickets ?? 0) {
            let score = "\(cur.batTeamName ?? "") \(Fmt.score(runs: cur.score, wickets: cur.wickets))"
            let detail = new.miniscore?.lastWicket?
                .replacingOccurrences(of: "  ", with: " ")
                .components(separatedBy: " - ").first ?? ""
            out.append(MatchAlert(kind: .wicket, title: "WICKET! \(score)",
                                  body: detail.isEmpty ? match : detail, flash: "WICKET"))
        }

        // Batting milestones: 50, 100, 150…
        let before = Dictionary(
            [old.miniscore?.batsmanStriker, old.miniscore?.batsmanNonStriker]
                .compactMap { $0 }.compactMap { b in b.id.map { ($0, b.runs ?? 0) } },
            uniquingKeysWith: { a, _ in a })
        for b in [new.miniscore?.batsmanStriker, new.miniscore?.batsmanNonStriker].compactMap({ $0 }) {
            guard let pid = b.id, let was = before[pid], let now = b.runs, now >= 50,
                  now / 50 > was / 50 else { continue }
            let mark = (now / 50) * 50
            let word = mark == 50 ? "Fifty" : mark == 100 ? "Hundred" : "\(mark)"
            out.append(MatchAlert(kind: .milestone, title: "\(word) for \(b.name ?? "batter")",
                                  body: "\(now) off \(b.balls ?? 0) balls · \(match)",
                                  flash: mark == 50 ? "FIFTY" : mark == 100 ? "100" : "\(mark)"))
        }
        return out
    }
}

/// Posts alerts as macOS notifications.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    func requestPermission() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(_ alert: MatchAlert) {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = alert.kind == .wicket ? .default : nil
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Show banners even while the panel is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
