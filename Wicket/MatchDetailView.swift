import SwiftUI

// MARK: - Match detail

struct MatchDetailView: View {
    @Environment(ScoreStore.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage("detailTab") private var tab: DetailTab = .summary
    let onChangeMatch: () -> Void

    enum DetailTab: String, CaseIterable, Identifiable {
        case summary = "Summary", commentary = "Commentary"
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            topBar

            if let c = store.centre, let h = c.matchHeader {
                let live = isLive(h)

                // 1. Score  2. Runs needed (or status)
                scoreCard(c, header: h)

                if live, let ms = c.miniscore {
                    // 3. Latest over
                    if let over = OverInfo.latest(in: c) {
                        latestOver(over)
                    }
                    // 4. Batters  5. Current bowler
                    if ms.batsmanStriker?.name?.isEmpty == false {
                        players(ms)
                    }
                }

                // 6. Tabs
                Divider()
                    .padding(.vertical, 4)
                tabSection(c, header: h, live: live)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 20)
            }

            if let id = store.selectedMatchId {
                Button {
                    openURL(CricbuzzAPI.webURL(matchId: id))
                } label: {
                    HStack(spacing: 5) {
                        Text("Open on Cricbuzz")
                        Image(systemName: "arrow.up.right").font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
    }

    // MARK: Header

    private var topBar: some View {
        HStack(spacing: 6) {
            Button(action: onChangeMatch) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .help("All matches")

            if let h = store.centre?.matchHeader {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(h.team1?.name ?? "") vs \(h.team2?.name ?? "")")
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
                    Text([h.matchDescription, h.seriesName].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if isLive(h) {
                    Tag(text: "LIVE", color: .red, filled: true)
                } else if let f = h.matchFormat {
                    Tag(text: f == "TEST" ? "Test" : f, color: .secondary)
                }
            } else {
                Spacer()
            }
        }
    }

    private func isLive(_ h: MatchHeader) -> Bool {
        let s = (h.state ?? "").lowercased()
        return !["complete", "preview", "upcoming", "abandon"].contains(s)
    }

    // MARK: 1–2. Score and chase

    private func scoreCard(_ c: MatchCentre, header h: MatchHeader) -> some View {
        let innings = (c.miniscore?.matchScoreDetails?.inningsScoreList ?? []).sorted { $0.inningsId < $1.inningsId }
        let currentId = innings.last?.inningsId
        let live = isLive(h)
        let chase = live ? Self.chase(c, header: h) : nil

        return VStack(alignment: .leading, spacing: 4) {
            ForEach(innings, id: \.inningsId) { inn in
                let batting = live && inn.inningsId == currentId
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(inn.batTeamName ?? "")
                        .font(.system(size: 13, weight: batting ? .bold : .medium))
                    if batting {
                        Image(systemName: "figure.cricket")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    Text(Fmt.score(runs: inn.score, wickets: inn.wickets, declared: inn.isDeclared))
                        .contentTransition(.numericText(value: Double(inn.score ?? 0)))
                        .animation(.snappy(duration: 0.35), value: inn.score)
                        .animation(.snappy(duration: 0.35), value: inn.wickets)
                        .font(.system(size: batting ? 18 : 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(batting || !live ? Color.primary : .secondary)
                    Text(Fmt.overs(inn.overs))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 30, alignment: .trailing)
                }
            }

            if let chase {
                chaseLine(chase, c)
                    .padding(.top, 4)
            } else if let status = h.status, !status.isEmpty {
                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(live ? Color.orange : .primary)
                    .padding(.top, 2)
            }

            if let ms = c.miniscore, live {
                HStack(spacing: 10) {
                    if let crr = ms.currentRunRate, crr > 0 {
                        HStack(spacing: 3) {
                            Text("CRR").foregroundStyle(.tertiary)
                            Text(Fmt.decimal(crr)).fontWeight(.medium).monospacedDigit()
                        }
                    }
                    Spacer(minLength: 0)
                    if let wp = c.winProbability { winChip(wp, header: h) }
                }
                .font(.caption)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            // Brief flash after a wicket (red), milestone (green) or result (blue).
            if let kind = store.highlight {
                let color: Color = kind == .wicket ? .red : kind == .milestone ? .green : .blue
                RoundedRectangle(cornerRadius: 9)
                    .fill(color.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(color.opacity(0.7), lineWidth: 1.5))
                    .overlay(alignment: .top) {
                        Text(kind == .wicket ? "WICKET" : kind == .milestone ? "MILESTONE" : "RESULT")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(color, in: Capsule())
                            .offset(y: -7)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: store.highlight)
    }

    /// "Need 168 off 90 balls · RRR 11.20"
    private func chaseLine(_ chase: (runs: Int, balls: Int?), _ c: MatchCentre) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("Need")
            Text("\(chase.runs)").font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: Double(chase.runs)))
                .animation(.snappy(duration: 0.35), value: chase.runs)
            if let b = chase.balls {
                Text("off")
                Text("\(b)").font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                Text(b == 1 ? "ball" : "balls")
            } else {
                Text(chase.runs == 1 ? "run" : "runs")
            }
            Spacer(minLength: 4)
            if let rrr = c.miniscore?.requiredRunRate, rrr > 0 {
                Text("RRR").foregroundStyle(.secondary)
                Text(Fmt.decimal(rrr)).fontWeight(.semibold).monospacedDigit()
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.orange)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }

    /// Runs and balls left when the batting side is chasing a target.
    static func chase(_ c: MatchCentre, header h: MatchHeader) -> (runs: Int, balls: Int?)? {
        guard let ms = c.miniscore, let target = ms.target, target > 0,
              let current = ms.matchScoreDetails?.inningsScoreList?.max(by: { $0.inningsId < $1.inningsId }),
              let score = current.score
        else { return nil }
        let runs = max(target - score, 0)
        var balls: Int?
        let status = h.status ?? ms.status ?? ""
        if let r = status.range(of: #"\d+ balls"#, options: .regularExpression) {
            balls = Int(status[r].split(separator: " ")[0])
        } else if let total = ["ODI": 50, "T20": 20, "T10": 10][h.matchFormat ?? ""], let ov = current.overs {
            let bowled = Int(ov) * 6 + Int(((ov - Double(Int(ov))) * 10).rounded())
            balls = max(total * 6 - bowled, 0)
        }
        return (runs, balls)
    }

    /// Tiny "RSA 99%" win-probability indicator for the favourite.
    @ViewBuilder
    private func winChip(_ wp: WinProbability, header h: MatchHeader) -> some View {
        let p1 = wp.team1?.percent ?? 0, p2 = wp.team2?.percent ?? 0
        if p1 + p2 > 0 {
            let fav = p1 >= p2 ? (wp.team1?.shortName ?? h.team1?.shortName ?? "", p1)
                               : (wp.team2?.shortName ?? h.team2?.shortName ?? "", p2)
            HStack(spacing: 3) {
                Image(systemName: "chart.bar.fill").font(.system(size: 8))
                Text("\(fav.0) \(Int(fav.1))%").monospacedDigit()
            }
            .foregroundStyle(.secondary)
            .help("Win probability")
        }
    }

    // MARK: 3. Latest over

    private func latestOver(_ over: OverInfo) -> some View {
        HStack(spacing: 4) {
            Text(over.inProgress ? "Over \(over.number)" : "Over \(over.number)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .leading)
            ForEach(Array(over.balls.enumerated()), id: \.offset) { _, b in
                BallChip(ball: b)
            }
            if over.inProgress {
                ForEach(0..<max(0, 6 - over.balls.count), id: \.self) { _ in
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
                        .frame(width: 18, height: 18)
                }
            }
            Spacer(minLength: 4)
            if let r = over.runs {
                Text("= \(r)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
    }

    // MARK: 4–5. Batters and current bowler

    @ViewBuilder
    private func players(_ ms: Miniscore) -> some View {
        playerBox("Batting", trailing: "R (B)") {
            ForEach(Array([ms.batsmanStriker, ms.batsmanNonStriker].compactMap { $0 }.enumerated()), id: \.offset) { idx, b in
                if let name = b.name, !name.isEmpty {
                    HStack(spacing: 5) {
                        playerName(name, onStrike: idx == 0)
                        Text("\(b.runs ?? 0)").fontWeight(.semibold)
                        Text("(\(b.balls ?? 0))").foregroundStyle(.secondary)
                    }
                }
            }
        }

        if let p = ms.partnerShip, let r = p.runs {
            HStack(spacing: 4) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 9))
                Text("Partnership")
                Text("\(r)").fontWeight(.semibold).foregroundStyle(.primary)
                Text("(\(p.balls ?? 0))")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, -4)
        }

        if let bw = ms.bowlerStriker, let name = bw.name, !name.isEmpty {
            playerBox("Bowling", trailing: "W-R (O)") {
                HStack(spacing: 5) {
                    playerName(name, onStrike: true)
                    Text("\(bw.wickets ?? 0)-\(bw.runs ?? 0)").fontWeight(.semibold)
                    Text("(\(Fmt.overs(bw.overs)))").foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A labelled, boxed group so batting and bowling read as separate blocks.
    private func playerBox<Content: View>(_ title: String, trailing: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                Spacer()
                Text(trailing)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(.tertiary)
            content()
        }
        .font(.system(size: 12).monospacedDigit())
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
    }

    private func playerName(_ name: String, onStrike: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(onStrike ? Color.orange : .clear)
                .frame(width: 5, height: 5)
            Text(name)
                .fontWeight(onStrike ? .semibold : .regular)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 6. Tabs

    private func tabSection(_ c: MatchCentre, header h: MatchHeader, live: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(DetailTab.allCases) { t in
                    let selected = t == tab
                    Button {
                        tab = t
                    } label: {
                        Text(t.rawValue)
                            .font(.system(size: 12, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Color.primary : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color(nsColor: .controlBackgroundColor))
                                        .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

            switch tab {
            case .summary: summary(c, header: h, live: live)
            case .commentary: commentary(Array(c.recentCommentary.prefix(4)))
            }
        }
    }

    @ViewBuilder
    private func summary(_ c: MatchCentre, header h: MatchHeader, live: Bool) -> some View {
        let ms = c.miniscore
        VStack(alignment: .leading, spacing: 5) {
            if live, let lw = ms?.lastWicket, !lw.isEmpty {
                infoLine("xmark.circle", "Last wkt", lw.replacingOccurrences(of: "  ", with: " "), tint: .red)
            }
            if live, let perf = ms?.latestPerformance, !perf.isEmpty {
                infoLine("chart.line.uptrend.xyaxis", "Recent",
                         perf.map { "\($0.label ?? ""): \($0.runs ?? 0)/\($0.wkts ?? 0)" }.joined(separator: " · "))
            }
            if let t = h.tossResults, let w = t.tossWinnerName, let d = t.decision {
                infoLine("circle.lefthalf.filled", "Toss", "\(w), chose to \(d.lowercased() == "bowling" ? "bowl" : "bat")")
            }
            if let v = h.venue, let name = v.name {
                infoLine("mappin.and.ellipse", "Venue", [name, v.city].compactMap { $0 }.joined(separator: ", "))
            }
        }
    }

    private func infoLine(_ symbol: String, _ label: String, _ text: String, tint: Color = .secondary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 13)
            Text(label).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
            Text(text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
    }

    @ViewBuilder
    private func commentary(_ items: [Commentary]) -> some View {
        if items.isEmpty {
            Text("No commentary yet").font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 7) {
                        let ball = Fmt.ball(item.ballMetric)
                        Text(ball.isEmpty ? "•" : ball)
                            .font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(item.isWicket || item.isBoundary ? Color.white : .secondary)
                            .frame(width: 32, height: 16)
                            .background(
                                Capsule().fill(item.isWicket ? Color.red
                                               : item.isBoundary ? Color.green
                                               : Color.primary.opacity(0.07))
                            )
                        Text(item.commText ?? "")
                            .font(.caption)
                            .foregroundStyle(ball.isEmpty ? .secondary : .primary)
                            .italic(ball.isEmpty)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - Latest over

struct OverInfo {
    let number: Int
    let balls: [String]
    let runs: Int?
    let inProgress: Bool

    /// The over in progress, or the last completed one between overs.
    static func latest(in c: MatchCentre) -> OverInfo? {
        let ms = c.miniscore
        let innings = ms?.matchScoreDetails?.inningsScoreList?.max { $0.inningsId < $1.inningsId }
        let bowled = innings?.overs ?? 0
        let done = Int(bowled)
        let ballsIn = Int(((bowled - Double(done)) * 10).rounded())
        let prev = c.completedOvers.first { Int($0.overNumber ?? 0) == done }

        if ballsIn > 0, ballsIn < 6, let seg = ms?.recentOvsStats?.split(separator: "|").last {
            let balls = seg.split(separator: " ").map(String.init).filter { $0 != "..." }
            if !balls.isEmpty {
                var runs: Int?
                if let after = prev?.scoreAfter, let now = innings?.score { runs = now - after }
                return OverInfo(number: done + 1, balls: balls, runs: runs, inProgress: true)
            }
        }
        if let prev, let summary = prev.overSummary {
            let balls = summary.split(separator: " ").map(String.init)
            if !balls.isEmpty {
                return OverInfo(number: done, balls: balls, runs: prev.overRuns, inProgress: false)
            }
        }
        return nil
    }
}

// MARK: - Small components

struct Tag: View {
    let text: String
    let color: Color
    var filled = false

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(filled ? color.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(filled ? .clear : color.opacity(0.5), lineWidth: 0.5))
    }
}

/// One delivery: wicket red, four green, six purple, dot ball as a dot.
struct BallChip: View {
    let ball: String

    var body: some View {
        let upper = ball.uppercased()
        let (fg, bg): (Color, Color) =
            upper.hasPrefix("W") && !upper.hasPrefix("WD") ? (.white, .red)
            : upper == "6" ? (.white, .purple)
            : upper == "4" ? (.white, .green)
            : upper == "0" ? (.secondary, Color.primary.opacity(0.06))
            : (.primary, Color.primary.opacity(0.1))
        Text(upper == "0" ? "•" : ball)
            .font(.system(size: ball.count > 2 ? 8 : 10, weight: .bold).monospacedDigit())
            .foregroundStyle(fg)
            .frame(minWidth: 18, minHeight: 18)
            .padding(.horizontal, ball.count > 2 ? 2 : 0)
            .background(bg, in: Capsule())
    }
}
