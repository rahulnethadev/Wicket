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

                // 6. Tabs (not needed once the match is over)
                if !isFinished(h) {
                    tabSection(c, header: h, live: live)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 20)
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
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(h.team1?.name ?? "") vs \(h.team2?.name ?? "")")
                        .font(Typo.title)
                        .lineLimit(1)
                    Text([h.matchDescription, h.seriesName].compactMap { $0 }.joined(separator: " · "))
                        .font(Typo.meta)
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
            if let id = store.selectedMatchId {
                Button {
                    openURL(CricbuzzAPI.webURL(matchId: id))
                } label: {
                    HStack(spacing: 3) {
                        Text("Cricbuzz")
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(Typo.metaStrong)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Open on Cricbuzz")
            }
        }
    }

    private func isFinished(_ h: MatchHeader) -> Bool {
        let s = (h.state ?? "").lowercased()
        return s == "complete" || s == "abandon" || s.contains("no result")
    }

    private func isLive(_ h: MatchHeader) -> Bool {
        let s = (h.state ?? "").lowercased()
        return !["complete", "preview", "upcoming", "abandon"].contains(s)
    }

    // MARK: 1–2. Score and chase

    private func scoreCard(_ c: MatchCentre, header h: MatchHeader) -> some View {
        let innings = (c.miniscore?.matchScoreDetails?.inningsScoreList ?? []).sorted { $0.inningsId < $1.inningsId }
        let live = isLive(h)
        let chase = live ? Self.chase(c, header: h) : nil

        return VStack(alignment: .leading, spacing: 8) {
            let sides = Self.sides(innings, header: h)
            let battingId = live ? innings.last?.batTeamId : nil
            let winnerId = live ? nil : Self.winnerId(h)
            HStack(alignment: .center, spacing: 6) {
                teamSide(sides.left, trailing: false, batting: battingId != nil && battingId == sides.left.id,
                         dimmed: Self.isDimmed(sides.left.id, battingId: battingId, winnerId: winnerId))
                Text("VS")
                    .font(Typo.metaStrong)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 2)
                teamSide(sides.right, trailing: true, batting: battingId != nil && battingId == sides.right.id,
                         dimmed: Self.isDimmed(sides.right.id, battingId: battingId, winnerId: winnerId))
            }

            if let chase {
                chaseLine(chase, c)
            } else if let status = h.status, !status.isEmpty {
                Text(status)
                    .font(Typo.status)
                    .foregroundStyle(live ? Color.orange : .primary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if let ms = c.miniscore, live {
                HStack(spacing: 10) {
                    if let crr = ms.currentRunRate, crr > 0 {
                        HStack(spacing: 4) {
                            SectionLabel("CRR")
                            Text(Fmt.decimal(crr)).font(Typo.bodyStrong.monospacedDigit())
                        }
                    }
                    Spacer(minLength: 0)
                    if let wp = c.winProbability { winChip(wp, header: h) }
                }
                .font(.caption)
            }
        }
        .card(padding: 12)
        .overlay {
            // Brief flash after a wicket (red), milestone (green) or result (blue).
            if let kind = store.highlight {
                let color: Color = kind == .wicket ? .red : kind == .milestone ? .green : .blue
                RoundedRectangle(cornerRadius: Card.radius)
                    .fill(color.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: Card.radius).strokeBorder(color.opacity(0.7), lineWidth: 1.5))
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

    // MARK: Two-sided score header

    struct TeamSide {
        let id: Int?
        let shortName: String
        let innings: [InningsScore]
    }

    /// Team that batted first on the left, the other on the right.
    static func sides(_ innings: [InningsScore], header h: MatchHeader) -> (left: TeamSide, right: TeamSide) {
        let t1 = (h.team1?.id, h.team1?.shortName ?? "")
        let t2 = (h.team2?.id, h.team2?.shortName ?? "")
        let (first, second) = innings.first?.batTeamId == t2.0 ? (t2, t1) : (t1, t2)
        func side(_ t: (Int?, String)) -> TeamSide {
            TeamSide(id: t.0, shortName: t.1, innings: innings.filter { $0.batTeamId == t.0 })
        }
        return (side(first), side(second))
    }

    /// The winner's team id, read from a status like "South Africa won by 3 wkts".
    static func winnerId(_ h: MatchHeader) -> Int? {
        let status = (h.status ?? "").lowercased()
        guard status.contains(" won") else { return nil }
        for t in [h.team1, h.team2].compactMap({ $0 }) where status.hasPrefix((t.name ?? "~").lowercased()) {
            return t.id
        }
        return nil
    }

    /// Live: the fielding side is dimmed. Finished: the losing side is dimmed.
    static func isDimmed(_ id: Int?, battingId: Int?, winnerId: Int?) -> Bool {
        if let battingId { return id != battingId }
        if let winnerId { return id != winnerId }
        return false
    }

    private func teamSide(_ side: TeamSide, trailing: Bool, batting: Bool, dimmed: Bool) -> some View {
        let logo = TeamLogo(imageId: store.imageId(forTeam: side.id), shortName: side.shortName, size: 38)
            .opacity(dimmed ? 0.75 : 1)
        let latest = side.innings.last
        let earlier = side.innings.dropLast()

        let info = VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
            HStack(spacing: 4) {
                if batting && trailing { battingMark }
                Text(side.shortName)
                    .font(Typo.team)
                    .foregroundStyle(.secondary)
                if batting && !trailing { battingMark }
            }
            if let latest {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    ForEach(Array(earlier), id: \.inningsId) { inn in
                        Text(Fmt.score(runs: inn.score, wickets: inn.wickets, declared: inn.isDeclared) + " &")
                            .font(Typo.bodyStrong.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Text(Fmt.score(runs: latest.score, wickets: latest.wickets, declared: latest.isDeclared))
                        .font(Typo.score)
                        .foregroundStyle(dimmed ? Color.secondary : .primary)
                        .contentTransition(.numericText(value: Double(latest.score ?? 0)))
                        .animation(.snappy(duration: 0.35), value: latest.score)
                        .animation(.snappy(duration: 0.35), value: latest.wickets)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Text("\(Fmt.overs(latest.overs)) ov")
                    .font(Typo.meta)
                    .foregroundStyle(.tertiary)
            } else {
                Text("Yet to bat")
                    .font(Typo.meta)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 4)
            }
        }

        return HStack(spacing: 8) {
            if trailing {
                Spacer(minLength: 0)
                info
                logo
            } else {
                logo
                info
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var battingMark: some View {
        Image(systemName: "figure.cricket")
            .font(.system(size: 10))
            .foregroundStyle(.orange)
            .help("Batting")
    }

    /// "Need 168 off 90 balls · RRR 11.20"
    private func chaseLine(_ chase: (runs: Int, balls: Int?), _ c: MatchCentre) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("Need")
            Text("\(chase.runs)").font(Typo.figure)
                .contentTransition(.numericText(value: Double(chase.runs)))
                .animation(.snappy(duration: 0.35), value: chase.runs)
            if let b = chase.balls {
                Text("off")
                Text("\(b)").font(Typo.figure)
                Text(b == 1 ? "ball" : "balls")
            } else {
                Text(chase.runs == 1 ? "run" : "runs")
            }
            Spacer(minLength: 4)
            if let rrr = c.miniscore?.requiredRunRate, rrr > 0 {
                Text("RRR").font(Typo.metaStrong).foregroundStyle(.secondary)
                Text(Fmt.decimal(rrr)).font(Typo.bodyStrong.monospacedDigit())
            }
        }
        .font(Typo.detail.weight(.medium))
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
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                SectionLabel(over.inProgress ? "This over" : "Last over")
                Text("Ov \(over.number)").font(Typo.meta).foregroundStyle(.tertiary)
            }
            .fixedSize()
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                ForEach(Array(over.balls.enumerated()), id: \.offset) { _, b in
                    BallChip(ball: b, size: 22)
                }
                if over.inProgress {
                    ForEach(0..<max(0, 6 - over.balls.count), id: \.self) { _ in
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                            .frame(width: 22, height: 22)
                    }
                }
            }
            if let r = over.runs {
                Text("\(r)")
                    .font(Typo.bodyStrong.monospacedDigit())
                    .frame(minWidth: 18, alignment: .trailing)
                    .help("Runs this over")
            }
        }
        .card(padding: 10)
    }

    // MARK: 4–5. Batters and current bowler

    private func players(_ ms: Miniscore) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                SectionLabel("Batting")
                Spacer()
                SectionLabel("R (B)")
            }
            ForEach(Array([ms.batsmanStriker, ms.batsmanNonStriker].compactMap { $0 }.enumerated()), id: \.offset) { idx, b in
                if let name = b.name, !name.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        playerName(name, onStrike: idx == 0)
                        Text("\(b.runs ?? 0)").font(Typo.figure)
                        Text("(\(b.balls ?? 0))").foregroundStyle(.secondary)
                            .frame(minWidth: 34, alignment: .trailing)
                    }
                }
            }
            if let p = ms.partnerShip, let r = p.runs {
                HStack(spacing: 4) {
                    Image(systemName: "person.2.fill").font(.system(size: 9))
                    Text("PARTNERSHIP").font(Typo.label).tracking(Typo.labelTracking)
                    Text("\(r)").font(Typo.bodyStrong.monospacedDigit()).foregroundStyle(.primary)
                    Text("(\(p.balls ?? 0))").font(Typo.detail.monospacedDigit())
                }
                .foregroundStyle(.secondary)
            }

            if let bw = ms.bowlerStriker, let name = bw.name, !name.isEmpty {
                Divider().padding(.vertical, 2)
                HStack {
                    SectionLabel("Bowling")
                    Spacer()
                    SectionLabel("W-R (O)")
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    playerName(name, onStrike: true)
                    Text("\(bw.wickets ?? 0)-\(bw.runs ?? 0)").font(Typo.figure)
                    Text("(\(Fmt.overs(bw.overs)))").foregroundStyle(.secondary)
                        .frame(minWidth: 34, alignment: .trailing)
                }
            }
        }
        .font(Typo.body.monospacedDigit())
        .card(padding: 12)
    }

    private func playerName(_ name: String, onStrike: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(onStrike ? Color.orange : .clear)
                .frame(width: 6, height: 6)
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
                            .font(Typo.heading)
                            .foregroundStyle(selected ? Color.primary : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.white)
                                        .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

            Group {
                switch tab {
                case .summary: summary(c, header: h, live: live)
                case .commentary: commentary(Array(c.recentCommentary.prefix(3)))
                }
            }
            .card(padding: 12)
        }
    }

    @ViewBuilder
    private func summary(_ c: MatchCentre, header h: MatchHeader, live: Bool) -> some View {
        let ms = c.miniscore
        VStack(alignment: .leading, spacing: 8) {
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
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(tint).frame(width: 14)
            Text(label.uppercased())
                .font(Typo.label)
                .tracking(Typo.labelTracking)
                .foregroundStyle(.secondary)
                .frame(width: 74, alignment: .leading)
            Text(text)
                .font(Typo.detail)
                .lineSpacing(2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func commentary(_ items: [Commentary]) -> some View {
        if items.isEmpty {
            Text("No commentary yet").font(Typo.detail).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: Space.s) {
                        let ball = Fmt.ball(item.ballMetric)
                        Text(ball.isEmpty ? "•" : ball)
                            .font(Typo.metaStrong)
                            .foregroundStyle(item.isWicket || item.isBoundary ? Color.white : .secondary)
                            .frame(width: 36, height: 18)
                            .background(
                                Capsule().fill(item.isWicket ? Color.red
                                               : item.isBoundary ? Color.green
                                               : Color.primary.opacity(0.07))
                            )
                        Text(item.commText ?? "")
                            .font(Typo.detail)
                            .lineSpacing(2)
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

enum Card {
    static let radius: CGFloat = 12
    /// Light grey behind the white cards.
    static let canvas = Color(red: 0.953, green: 0.953, blue: 0.965)
}

extension View {
    /// White card with a soft shadow, lifted off the grey panel.
    func card(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Card.radius)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
            )
            .overlay(RoundedRectangle(cornerRadius: Card.radius).stroke(Color.black.opacity(0.05), lineWidth: 0.5))
    }
}

/// Small uppercase heading used at the top of each card.
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(Typo.label)
            .tracking(Typo.labelTracking)
            .foregroundStyle(.secondary)
    }
}

struct Tag: View {
    let text: String
    let color: Color
    var filled = false

    var body: some View {
        Text(text)
            .font(Typo.metaStrong)
            .tracking(0.4)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(filled ? color.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(filled ? .clear : color.opacity(0.5), lineWidth: 0.5))
    }
}

/// One delivery: wicket red, four green, six purple, dot ball as a dot.
struct BallChip: View {
    let ball: String
    var size: CGFloat = 18

    var body: some View {
        let upper = ball.uppercased()
        let (fg, bg): (Color, Color) =
            upper.hasPrefix("W") && !upper.hasPrefix("WD") ? (.white, .red)
            : upper == "6" ? (.white, .purple)
            : upper == "4" ? (.white, .green)
            : upper == "0" ? (.secondary, Color.primary.opacity(0.06))
            : (.primary, Color.primary.opacity(0.1))
        Text(upper == "0" ? "•" : ball)
            .font(.system(size: ball.count > 2 ? size * 0.36 : size * 0.46, weight: .bold).monospacedDigit())
            .foregroundStyle(fg)
            .frame(minWidth: size, minHeight: size)
            .padding(.horizontal, ball.count > 2 ? 2 : 0)
            .background(bg, in: Capsule())
    }
}
