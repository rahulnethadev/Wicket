import SwiftUI

struct MenuContentView: View {
    @Environment(ScoreStore.self) private var store
    @State private var showingList = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if store.selectedMatchId == nil || showingList {
                    MatchListView { id in
                        store.selectedMatchId = id
                        showingList = false
                    }
                } else {
                    MatchDetailView(onChangeMatch: { showingList = true })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
            FooterView(showingList: $showingList)
        }
        .frame(width: 360)
    }
}

// MARK: - Match list

enum MatchTab: String, CaseIterable, Identifiable {
    case live = "Live", completed = "Completed", upcoming = "Upcoming"
    var id: Self { self }

    func contains(_ i: MatchInfo) -> Bool {
        switch self {
        case .live: i.isLive
        case .upcoming: i.isUpcoming
        case .completed: !i.isLive && !i.isUpcoming
        }
    }

    var emptyText: String {
        switch self {
        case .live: "No live matches right now"
        case .completed: "No recent results"
        case .upcoming: "No upcoming matches"
        }
    }

    var symbol: String {
        switch self {
        case .live: "dot.radiowaves.left.and.right"
        case .completed: "checkmark.circle"
        case .upcoming: "calendar"
        }
    }
}

struct MatchListView: View {
    @Environment(ScoreStore.self) private var store
    let onSelect: (Int) -> Void

    @State private var tab: MatchTab?
    @State private var contentHeight: CGFloat = 0

    private var currentTab: MatchTab {
        if let tab { return tab }
        // Default: the tab holding the selected match, else Live if anything is on.
        if let sel = store.selectedHomeMatch,
           let t = MatchTab.allCases.first(where: { $0.contains(sel.matchInfo) }) { return t }
        return count(.live) > 0 ? .live : (count(.upcoming) > 0 ? .upcoming : .completed)
    }

    private func count(_ t: MatchTab) -> Int {
        store.matches.filter { t.contains($0.matchInfo) }.count
    }

    var body: some View {
        let visible = store.matches.filter { currentTab.contains($0.matchInfo) }

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "cricket.ball.fill")
                    .foregroundStyle(.tint)
                Text("Wicket")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Spacer()
                if store.isLoading { ProgressView().controlSize(.mini) }
            }

            tabBar

            if store.matches.isEmpty {
                placeholder(store.isLoading || store.lastUpdated == nil
                            ? nil : (store.lastError ?? "No matches right now"))
            } else if visible.isEmpty {
                placeholder(currentTab.emptyText, symbol: currentTab.symbol)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(groups(visible), id: \.title) { group in
                            sectionHeader(group)
                            ForEach(group.matches) { m in
                                MatchCard(match: m,
                                          isSelected: m.id == store.selectedMatchId,
                                          favouriteTeamId: store.favouriteTeam?.id,
                                          showSeries: group.isFavourite) {
                                    onSelect(m.id)
                                }
                            }
                        }
                    }
                    .background(GeometryReader { geo in
                        Color.clear.preference(key: HeightKey.self, value: geo.size.height)
                    })
                }
                .onPreferenceChange(HeightKey.self) { contentHeight = $0 }
                // A ScrollView has no ideal height inside a MenuBarExtra window,
                // so size it to its measured content, capped.
                .frame(height: min(max(contentHeight, 60), 460))
                .scrollIndicators(.automatic)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: Grouping

    private struct MatchGroup {
        let title: String
        let matches: [HomeMatch]
        var isFavourite = false
    }

    /// Favourite team's matches first, then one group per series in feed order.
    private func groups(_ matches: [HomeMatch]) -> [MatchGroup] {
        var result: [MatchGroup] = []
        var rest = matches
        if let fav = store.favouriteTeam {
            let mine = matches.filter { [$0.matchInfo.team1.teamId, $0.matchInfo.team2.teamId].contains(fav.id) }
            if !mine.isEmpty {
                result.append(MatchGroup(title: fav.name, matches: mine, isFavourite: true))
                let ids = Set(mine.map(\.id))
                rest.removeAll { ids.contains($0.id) }
            }
        }
        var order: [String] = []
        var bySeries: [String: [HomeMatch]] = [:]
        for m in rest {
            let key = m.matchInfo.seriesName ?? "Other"
            if bySeries[key] == nil { order.append(key) }
            bySeries[key, default: []].append(m)
        }
        result += order.map { MatchGroup(title: $0, matches: bySeries[$0] ?? []) }
        return result
    }

    private func sectionHeader(_ group: MatchGroup) -> some View {
        HStack(spacing: 5) {
            if group.isFavourite {
                Image(systemName: "star.fill").foregroundStyle(.yellow)
            }
            Text(group.title)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            if group.matches.count > 1 {
                Text("\(group.matches.count)").monospacedDigit()
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 2)
        .padding(.top, 6)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(MatchTab.allCases) { t in
                let selected = t == currentTab
                let n = count(t)
                Button {
                    withAnimation(.snappy(duration: 0.2)) { tab = t }
                } label: {
                    HStack(spacing: 5) {
                        if t == .live {
                            Circle().fill(n > 0 ? Color.red : Color.secondary.opacity(0.5))
                                .frame(width: 6, height: 6)
                        }
                        Text(t.rawValue)
                        if n > 0 {
                            Text("\(n)")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(selected ? 0.1 : 0.07), in: Capsule())
                        }
                    }
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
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
    }

    private func placeholder(_ text: String?, symbol: String = "cricket.ball") -> some View {
        VStack(spacing: 6) {
            if let text {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct MatchCard: View {
    let match: HomeMatch
    let isSelected: Bool
    var favouriteTeamId: Int? = nil
    /// Off when the card sits under a series heading that already names it.
    var showSeries = true
    let action: () -> Void
    @State private var hovering = false

    private var info: MatchInfo { match.matchInfo }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(info.matchFormat.map { $0 == "TEST" ? "Test" : $0 } ?? "")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.secondary.opacity(0.5), lineWidth: 0.5))
                        .foregroundStyle(.secondary)
                    Text((showSeries ? [info.matchDesc, info.seriesName] : [info.matchDesc])
                            .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "menubar.rectangle")
                            .font(.caption)
                            .foregroundStyle(.tint)
                            .help("Showing in the menu bar")
                    }
                }

                VStack(spacing: 3) {
                    teamLine(info.team1, match.matchScore?.team1Score)
                    teamLine(info.team2, match.matchScore?.team2Score)
                }

                footer
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.primary.opacity(hovering ? 0.08 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private func isWinner(_ team: Team) -> Bool {
        let s = (info.status ?? "").lowercased()
        return s.contains("won") && s.hasPrefix(team.teamName.lowercased())
    }

    private func isBatting(_ team: Team) -> Bool {
        info.isLive && info.currBatTeamId == team.teamId
    }

    private func teamLine(_ team: Team, _ score: TeamScore?) -> some View {
        let innings = score?.all ?? []
        let completed = !info.isLive && !info.isUpcoming
        let dim = completed && !isWinner(team) && (info.status ?? "").lowercased().contains("won")
        let emphasised = isWinner(team) || isBatting(team)

        return HStack(spacing: 6) {
            Text(team.teamName)
                .font(.system(size: 13, weight: emphasised ? .semibold : .regular))
                .lineLimit(1)
            if team.teamId == favouriteTeamId {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.yellow)
                    .help("Favourite team")
            }
            if isBatting(team) {
                Image(systemName: "figure.cricket")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .help("Batting")
            }
            if isWinner(team) {
                Image(systemName: "trophy.fill")
                    .font(.caption2)
                    .foregroundStyle(.yellow)
            }
            Spacer(minLength: 8)
            if !innings.isEmpty {
                Text(innings.map { Fmt.score(runs: $0.runs, wickets: $0.wickets, declared: $0.isDeclared) }
                        .joined(separator: " & "))
                    .font(.system(size: 13, weight: emphasised ? .semibold : .regular).monospacedDigit())
                if let last = innings.last, innings.count == 1 {
                    Text(Fmt.overs(last.overs) + " ov")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 38, alignment: .trailing)
                }
            }
        }
        .foregroundStyle(dim ? .secondary : .primary)
    }

    @ViewBuilder
    private var footer: some View {
        if info.isUpcoming, let d = info.startDateValue {
            HStack(spacing: 4) {
                Image(systemName: "clock")
                Text(Self.startText(d))
                Spacer(minLength: 4)
                Text(d, style: .relative)
                    .foregroundStyle(.tertiary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        } else if let status = info.status, !status.isEmpty {
            Text(status)
                .font(.caption.weight(info.isLive ? .medium : .regular))
                .foregroundStyle(info.isLive ? Color.orange : .secondary)
                .lineLimit(1)
        }
    }

    private static func startText(_ d: Date) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today, \(time)" }
        if cal.isDateInTomorrow(d) { return "Tomorrow, \(time)" }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }
}

// MARK: - Footer

struct FooterView: View {
    @Environment(ScoreStore.self) private var store
    @Binding var showingList: Bool
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        HStack(spacing: 10) {
            if showingList, store.selectedMatchId != nil {
                Button("Back") { showingList = false }
            }
            Spacer()
            if store.isStale {
                HStack(spacing: 3) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(store.lastSuccess.map { "Out of date · \($0.formatted(date: .omitted, time: .shortened))" }
                         ?? (store.lastError ?? "Out of date"))
                }
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(1)
                .help("Couldn't reach Cricbuzz. The score shown may be old.")
            } else if let t = store.lastSuccess {
                Text("Updated \(t.formatted(date: .omitted, time: .standard))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button {
                store.alertsEnabled.toggle()
            } label: {
                Image(systemName: store.alertsEnabled ? "bell.fill" : "bell.slash")
            }
            .help(store.alertsEnabled ? "Alerts on: wickets, fifties, hundreds, result" : "Alerts off")
            Button {
                Task { await store.refresh(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh")
            Menu {
                Picker("Menu Bar Text", selection: Binding(
                    get: { store.menuBarStyle },
                    set: { store.menuBarStyle = $0 }
                )) {
                    ForEach(MenuBarStyle.allCases) { Text($0.label).tag($0) }
                }

                Picker("Favourite Team", selection: Binding(
                    get: { store.favouriteTeam },
                    set: { store.favouriteTeam = $0 }
                )) {
                    Text("None").tag(FavouriteTeam?.none)
                    Divider()
                    ForEach(store.knownTeams) { team in
                        Text(team.name).tag(FavouriteTeam?.some(team))
                    }
                }

                Divider()
                if store.selectedMatchId != nil {
                    Button("Remove Score from Menu Bar") {
                        store.selectedMatchId = nil
                        showingList = false
                    }
                }
                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { on in
                        LoginItem.set(on)
                        launchAtLogin = LoginItem.isEnabled
                    }
                ))
                Divider()
                Button("Quit Wicket") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings")
            .onAppear { launchAtLogin = LoginItem.isEnabled }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
