//
//  PoketchPanels+Work.swift
//  PokeNotch
//
//  Work apps: Quests (Reminders), Memo Pad, Radio, GitHub, Claude PP, Field
//  Moves (Shortcuts), Fly (bookmarks) and the App Bag (app collections).
//

import SwiftUI

// MARK: - Quests

struct QuestsApp: View {
    @ObservedObject var hub: PoketchHub
    @State private var newQuest = ""

    var body: some View {
        PoketchSplit(caption: hub.questsAccess ? "\(hub.quests.count) OPEN" : "QUEST LOG") {
            if !hub.questsAccess {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Quest log")
                    Text("Your Reminders become quests here: what's due first on top, and you check them off right in the notch.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Allow Reminders") { hub.requestQuestAccess() }
                        .buttonStyle(.game(PokeGameColors.run, compact: true))
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            if hub.quests.isEmpty {
                                Text("Every quest is complete! \(hub.partnerName) is proud of you.")
                                    .font(.poke(10)).foregroundStyle(PokeUI.dim)
                            }
                            ForEach(hub.quests) { quest in
                                QuestRow(quest: quest) { hub.completeQuest(quest) }
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        PoketchField(prompt: "New quest…", text: $newQuest, onSubmit: add)
                        Button("Add", action: add).buttonStyle(PokeMiniButtonStyle())
                    }
                }
            }
        }
    }

    private func add() {
        hub.addQuest(newQuest)
        newQuest = ""
    }
}

private struct QuestRow: View {
    let quest: QuestItem
    let onDone: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onDone) {
                PokeBallMark(filled: hovering, size: 12)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel("Complete \(quest.title)")
            Text(quest.title).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
            Spacer(minLength: 4)
            if let due = quest.due {
                Text(dueLabel(due)).font(.poke(8.5)).foregroundStyle(due < Date() ? PokeUI.red : PokeUI.dim)
            }
        }
        .padding(.vertical, 1)
    }

    private func dueLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "TODAY" }
        if Calendar.current.isDateInTomorrow(date) { return "TOMORROW" }
        return date.formatted(.dateTime.day().month(.abbreviated)).uppercased()
    }
}

// MARK: - Memo Pad

struct MemoApp: View {
    @ObservedObject var hub: PoketchHub
    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        PoketchSplit(caption: "\(text.count) CHARS") {
            VStack(alignment: .leading, spacing: 5) {
                TextEditor(text: $text)
                    .font(.poke(11))
                    .foregroundStyle(PokeUI.text)
                    .scrollContentBackground(.hidden)
                    .background(PokeUI.ink.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                HStack {
                    Text("Saved in the Pokétch.").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                    Spacer()
                    Button("Copy") { PasteboardReader.copy(text); hub.message = "Memo copied." }
                        .buttonStyle(PokeMiniButtonStyle())
                    Button("Clear") { text = "" }.buttonStyle(PokeMiniButtonStyle())
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            text = hub.state.memo
            loaded = true
        }
        // Saves a moment after you stop typing (not on every key).
        .task(id: text) {
            guard loaded, text != hub.state.memo else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            hub.mutate { $0.memo = text }
        }
        .onDisappear {
            if loaded, text != hub.state.memo { hub.mutate { $0.memo = text } }
        }
    }
}

// MARK: - Radio (PokéGear)

/// The PokéGear Radio: the station's FM frequency, the song's cover,
/// a tuning dial you can click to jump, game keys and the radio's text box.
struct RadioApp: View {
    @EnvironmentObject private var nowPlaying: NowPlayingService
    @EnvironmentObject private var game: GameStore

    var body: some View {
        let track = nowPlaying.track
        let playing = track?.isPlaying ?? false
        let partner = game.activePokemon()
        HStack(spacing: 10) {
            VStack(spacing: 3) {
                Spacer(minLength: 0)
                PartnerSprite(path: partner?.spriteLocalPath, size: 54, activity: playing ? .dancing : .idle,
                              bounceTick: game.keyTick, reaction: game.partnerReaction,
                              balloonSize: 20, balloonLift: 0.5)
                    .background(alignment: .bottom) {
                        BattlePlatform(color: partner?.typeColor ?? PokeUI.blue, width: 60).offset(y: 6)
                    }
                Text(playing ? "DANCING" : "LISTENING").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                Spacer(minLength: 0)
            }
            .frame(width: 84)
            .frame(maxHeight: .infinity)
            .gamePanel(tint: partner?.typeColor ?? PokeUI.blue)
            VStack(spacing: 6) {
                gear(track, playing: playing)
                PokeDialogBox(text: RadioRules.onAirLine(partner: partner?.displayName ?? "Your Pokémon",
                                                         title: track?.title, artist: track?.artist, playing: playing))
                    .frame(height: 38)
            }
        }
    }

    private func gear(_ track: NowPlayingService.Track?, playing: Bool) -> some View {
        VStack(spacing: 6) {
            // The PokéGear's top line: device, station, frequency.
            HStack(spacing: 6) {
                Text("POKéGEAR").font(.poke(9)).foregroundStyle(PokeUI.gold)
                Text("RADIO").font(.poke(9)).foregroundStyle(PokeUI.text)
                Spacer(minLength: 4)
                Text(RadioRules.channel(on: Date())).font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                Text(track.map { RadioRules.frequencyLabel(RadioRules.frequency(for: $0.title)) } ?? "FM --.-")
                    .font(.poke(12)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            }
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(PokeUI.red).frame(height: 2).offset(y: 2) }
            HStack(alignment: .top, spacing: 12) {
                RadioArtwork(image: track?.artwork, size: 100, spinning: playing)
                    .padding(3)
                    .poketchCard(fill: PokeUI.ink, radius: 5)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SectionLabel(text: track == nil ? "Off the air" : (playing ? "Now on air" : "Paused"))
                        Spacer()
                        PokeEqualizer(playing: playing, columns: 6, segments: 4, cell: 3.5)
                    }
                    Text(track?.title ?? "Only static…").font(.poke(13.5)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
                    Text(track.map { [$0.artist, $0.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") } ?? "Press PLAY to tune back in.")
                        .font(.poke(9.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                    if let track {
                        TimelineView(.periodic(from: .now, by: 0.5)) { context in
                            VStack(spacing: 2) {
                                RadioTuner(needle: track.progress(at: context.date)) { f in
                                    guard track.duration > 0 else { return }
                                    nowPlaying.seek(to: f * track.duration)
                                }
                                HStack {
                                    Text(ClockFormat.duration(track.elapsed(at: context.date)))
                                    Spacer()
                                    Text(ClockFormat.duration(track.duration))
                                }
                                .font(.poke(8)).foregroundStyle(PokeUI.dim)
                            }
                        }
                    } else {
                        RadioTuner(needle: 0)
                    }
                    HStack(spacing: 8) {
                        Button { nowPlaying.previousTrack() } label: { Image(systemName: "backward.fill") }
                            .buttonStyle(.gameSecondary(compact: true))
                            .accessibilityLabel("Previous track")
                        Button { nowPlaying.togglePlayPause() } label: {
                            Label(playing ? "PAUSE" : "PLAY", systemImage: playing ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.game(PokeGameColors.fight, compact: true))
                        Button { nowPlaying.nextTrack() } label: { Image(systemName: "forward.fill") }
                            .buttonStyle(.gameSecondary(compact: true))
                            .accessibilityLabel("Next track")
                    }
                }
            }
        }
        .padding(8)
        .poketchCard()
    }
}

// MARK: - GitHub

struct GitHubApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: contributionsCaption) {
            if !hub.githubConnected {
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(text: "GitHub")
                    Text("Connect GitHub in PokeNotch Settings (the same token that turns commits into EXP) to see pull requests here.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                }
            } else if let board = hub.github {
                HStack(alignment: .top, spacing: 10) {
                    column(title: "Waiting for you", rows: board.waiting, empty: "No trainers are waiting. Nice!", showChecks: false)
                    Rectangle().fill(PokeUI.frame.opacity(0.12)).frame(width: 1)
                    column(title: "Yours", rows: board.mine, empty: "No open pull requests.", showChecks: true)
                }
            } else {
                Text(hub.githubLoading ? "Checking GitHub…" : "Couldn't reach GitHub. Try again in a bit.")
                    .font(.poke(10)).foregroundStyle(PokeUI.dim)
            }
        }
    }

    private var contributionsCaption: String {
        guard let total = hub.github?.contributions else { return "GITHUB" }
        return "\(total) THIS YEAR"
    }

    private func column(title: String, rows: [PullRequestRow], empty: String, showChecks: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                SectionLabel(text: title)
                Spacer()
                Text("\(rows.count)").font(.poke(10)).foregroundStyle(rows.isEmpty ? PokeUI.dim : PokeUI.gold)
            }
            if rows.isEmpty {
                Text(empty).font(.poke(9)).foregroundStyle(PokeUI.dim)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(rows) { pr in
                        Button {
                            if let url = pr.url { NSWorkspace.shared.open(url) }
                        } label: {
                            HStack(spacing: 5) {
                                if showChecks {
                                    Text(pr.checks.tag).font(.poke(7.5))
                                        .foregroundStyle(checkColor(pr.checks))
                                        .frame(width: 22)
                                }
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(pr.title).font(.poke(9.5)).lineLimit(1)
                                    Text("\(pr.repo.split(separator: "/").last.map(String.init) ?? pr.repo) #\(pr.number)\(showChecks ? "" : " · \(pr.author)")")
                                        .font(.poke(7.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                                }
                            }
                        }
                        .buttonStyle(PokeMenuItemStyle(size: 9.5))
                        .frame(height: 24)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func checkColor(_ state: CheckState) -> Color {
        switch state {
        case .passing: PokeUI.green
        case .failing: Color(hex: 0xB45CD6)
        case .pending: PokeUI.gold
        case .none: PokeUI.dim
        }
    }
}

// MARK: - Claude PP

/// Claude usage as a Pokémon's PP and MOVES page. The weekly PP leads (since
/// your weekly reset, or the last 7 days); the 5-hour session line shows only
/// on plans that have one (read from Claude Code's plan tier, or forced on/off).
struct ClaudeApp: View {
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore
    @State private var settings = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let c = hub.claude {
                HStack(spacing: 10) {
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        PoketchPartner(size: 54, idle: c.weekly.ppLeft > 0)
                        Text(ClaudeUsageRules.mood(ppLeft: c.weekly.ppLeft)).font(.poke(8))
                            .foregroundStyle(ppColor(c.weekly.ppLeft))
                            .multilineTextAlignment(.center).lineLimit(2)
                        Text(c.plan.title).font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                            .padding(.horizontal, 4).frame(height: 13)
                            .background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.ink.opacity(0.6)))
                        Spacer(minLength: 0)
                    }
                    .frame(width: 84)
                    .frame(maxHeight: .infinity)
                    .gamePanel(tint: PokeUI.blue)
                    VStack(spacing: 8) {
                        ppBox(c, now: context.date)
                        HStack(alignment: .top, spacing: 10) {
                            moves(c.weekly)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            Rectangle().fill(PokeUI.frame.opacity(0.12)).frame(width: 1)
                            Group {
                                if settings { settingsColumn } else { log(c) }
                            }
                            .frame(width: 176, alignment: .topLeading)
                        }
                        .padding(8)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .poketchCard()
                    }
                }
            } else {
                PoketchSplit(caption: "CLAUDE") {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel(text: "Claude PP")
                        Text(hub.claudeMissing
                             ? "No Claude Code logs found on this Mac (~/.claude/projects). Use Claude Code and your PP shows up here."
                             : "Reading your usage…")
                            .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // The battle HP box: the weekly PP, and the 5-hour session when your plan has one.
    private func ppBox(_ c: ClaudeUsageSummary, now: Date) -> some View {
        let w = c.weekly
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("WEEKLY").font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                Text("\(w.messages) replies · \(ClaudeUsageRules.compact(w.used)) of \(ClaudeUsageRules.compact(w.fullPP))")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                Spacer(minLength: 4)
                Text("PP").font(.poke(10)).foregroundStyle(PokeUI.gold)
                Text("\(Int((w.ppLeft * 100).rounded()))/100").font(.poke(17)).foregroundStyle(PokeUI.text).pokeTextShadow()
            }
            HPBar(fraction: w.ppLeft, height: 7)
            HStack(spacing: 6) {
                Text(resetLine(w, now: now)).font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                Spacer(minLength: 4)
                Text(paceLine(w)).font(.poke(8.5)).foregroundStyle(w.runsOutAt != nil ? PokeUI.red : PokeUI.green).lineLimit(1)
            }
            if hub.state.claudeSession.shows(for: c.plan) {
                Rectangle().fill(PokeUI.frame.opacity(0.1)).frame(height: 1)
                HStack(spacing: 6) {
                    Text("5H").font(.poke(7.5)).foregroundStyle(PokeUI.ink)
                        .padding(.horizontal, 3).frame(height: 11)
                        .background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                    HPBar(fraction: c.ppLeft, height: 4).frame(width: 120)
                    Text("\(Int((c.ppLeft * 100).rounded()))%").font(.poke(8.5)).foregroundStyle(PokeUI.text)
                    Spacer(minLength: 4)
                    Text(c.resetsAt.map { "session restores \(ClockFormat.time($0))" } ?? "no session open")
                        .font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .poketchCard(fill: PokeUI.panelAlt)
    }

    private func resetLine(_ w: ClaudeWeek, now: Date) -> String {
        guard let reset = w.resetsAt else { return "Last 7 days · set your reset in SET" }
        let day = ClaudeUsageRules.weekdayNames[Calendar.current.component(.weekday, from: reset) - 1]
        return "Restores \(day) \(ClockFormat.time(reset)) · in \(max(0, reset.timeIntervalSince(now)).shortCountdown)"
    }

    private func paceLine(_ w: ClaudeWeek) -> String {
        if let out = w.runsOutAt {
            if out.timeIntervalSinceNow <= 60 { return "Out of PP!" }
            let day = ClaudeUsageRules.weekdayNames[Calendar.current.component(.weekday, from: out) - 1]
            return "At this pace: empty \(day) \(ClockFormat.time(out))"
        }
        return w.resetsAt != nil && w.perHour > 0 ? "At this pace it lasts the week" : ""
    }

    // Each model as a move: its type chip, name and share of the week.
    private func moves(_ w: ClaudeWeek) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionLabel(text: "Moves this week")
            if w.byModel.isEmpty {
                Text("No moves used yet. PP is full!").font(.poke(9)).foregroundStyle(PokeUI.dim)
            }
            ForEach(w.byModel.prefix(3), id: \.name) { move in
                let share = w.used > 0 ? Double(move.tokens) / Double(w.used) : 0
                HStack(spacing: 6) {
                    TypeChip(type: ClaudeUsageRules.moveType(move.name))
                    Text(move.name).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
                        .frame(width: 58, alignment: .leading)
                    GameBar(fraction: share, colors: [TypePalette.color(ClaudeUsageRules.moveType(move.name))], height: 4)
                    Text(ClaudeUsageRules.compact(move.tokens)).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                        .frame(width: 38, alignment: .trailing)
                }
            }
            Spacer(minLength: 0)
            if !w.byProject.isEmpty {
                SectionLabel(text: "Trained in")
                ForEach(w.byProject.prefix(2), id: \.name) { project in
                    PoketchStat(label: project.name, value: ClaudeUsageRules.compact(project.tokens))
                }
            }
        }
    }

    // Today, the best week, the last 7 days.
    private func log(_ c: ClaudeUsageSummary) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                SectionLabel(text: "Training log")
                Spacer()
                Button("SET") { settings = true }.buttonStyle(PokeMiniButtonStyle())
            }
            PoketchStat(label: "Today", value: ClaudeUsageRules.compact(c.today))
            PoketchStat(label: "Best week", value: ClaudeUsageRules.compact(c.weekly.best), color: PokeUI.dim)
            WeekBars(values: c.daily)
                .frame(height: 40)
        }
    }

    // Weekly reset (day + hour), weekly full PP, and the 5-hour line.
    private var settingsColumn: some View {
        let reset = hub.state.claudeWeeklyReset
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel(text: "Settings")
                Spacer()
                Button("DONE") { settings = false }.buttonStyle(PokeMiniButtonStyle())
            }
            setting("RESETS") {
                PoketchCycler(values: Array(0...7), selection: Binding(
                    get: { reset?.weekday ?? 0 },
                    set: { day in hub.updateClaude { s in
                        s.claudeWeeklyReset = day == 0 ? nil : ClaudeWeeklyReset(weekday: day, hour: s.claudeWeeklyReset?.hour ?? 10)
                    } }
                ), label: { $0 == 0 ? "ROLLING" : ClaudeUsageRules.weekdayNames[$0 - 1] }, width: 92)
            }
            if let reset {
                setting("AT") {
                    PoketchCycler(values: Array(0...23), selection: Binding(
                        get: { reset.hour },
                        set: { hour in hub.updateClaude { $0.claudeWeeklyReset?.hour = hour } }
                    ), label: { String(format: "%02d:00", $0) }, width: 92)
                }
            }
            setting("FULL PP") {
                PoketchCycler(values: ClaudeUsageRules.weeklyBudgets, selection: Binding(
                    get: { hub.state.claudeWeeklyBudget },
                    set: { budget in hub.updateClaude { $0.claudeWeeklyBudget = budget } }
                ), label: { $0.map { ClaudeUsageRules.compact($0) } ?? "AUTO" }, width: 92)
            }
            setting("5H LINE") {
                PoketchCycler(values: ClaudeSessionLine.allCases, selection: Binding(
                    get: { hub.state.claudeSession },
                    set: { line in hub.updateClaude { $0.claudeSession = line } }
                ), label: { $0.title }, width: 92)
            }
            Text("Reset day: Claude → Settings → Usage.").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
        }
    }

    private func setting<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.poke(8)).foregroundStyle(PokeUI.dim)
            Spacer(minLength: 2)
            control()
        }
        .frame(height: 22)
    }

    private func ppColor(_ pp: Double) -> Color {
        pp >= 0.5 ? PokeUI.green : (pp >= 0.2 ? PokeUI.gold : PokeUI.red)
    }
}

/// Seven little bars (oldest left), today highlighted.
private struct WeekBars: View {
    let values: [Int]

    var body: some View {
        GeometryReader { geo in
            let top = max(1, values.max() ?? 1)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(i == values.count - 1 ? PokeUI.gold : PokeUI.blue.opacity(0.8))
                            .frame(height: max(2, (geo.size.height - 10) * CGFloat(v) / CGFloat(top)))
                        Text(dayLetter(back: values.count - 1 - i)).font(.poke(6.5)).foregroundStyle(PokeUI.dim)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: geo.size.height, alignment: .bottom)
        }
    }

    private func dayLetter(back: Int) -> String {
        let day = Calendar.current.date(byAdding: .day, value: -back, to: Date()) ?? Date()
        return String(day.formatted(.dateTime.weekday(.narrow)))
    }
}

// MARK: - Field Moves (Shortcuts)

struct FieldMovesApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                SectionLabel(text: "Field moves")
                if hub.state.fieldMoves.isEmpty {
                    Text("Teach a shortcut from the list and \(hub.partnerName) can use it here in one click.")
                        .font(.poke(9.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(hub.state.fieldMoves, id: \.self) { name in
                        Button(name) { hub.useFieldMove(name) }
                            .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .poketchCard()
            VStack(alignment: .leading, spacing: 3) {
                SectionLabel(text: "Shortcuts")
                if hub.shortcuts.isEmpty {
                    Text("No shortcuts found. Make one in the Shortcuts app.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(hub.shortcuts, id: \.self) { name in
                            let taught = hub.state.fieldMoves.contains(name)
                            Button { hub.toggleFieldMove(name) } label: {
                                HStack {
                                    Text(name).lineLimit(1)
                                    Spacer()
                                    Text(taught ? "FORGET" : "TEACH").font(.poke(7.5))
                                        .foregroundStyle(taught ? PokeUI.dim : PokeUI.gold)
                                }
                            }
                            .buttonStyle(PokeMenuItemStyle(size: 9.5))
                        }
                    }
                }
            }
            .padding(8)
            .frame(width: 190)
            .frame(maxHeight: .infinity, alignment: .top)
            .gamePanel(tint: PokeUI.blue)
        }
    }
}

// MARK: - Fly (bookmarks)

struct FlyApp: View {
    @ObservedObject var hub: PoketchHub
    @State private var address = ""
    @State private var name = ""

    var body: some View {
        PoketchSplit(caption: "TOWN MAP") {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    SectionLabel(text: "Fly to…")
                    if hub.state.fly.isEmpty {
                        Text("Add the sites you open every day. One click and you're there.")
                            .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(hub.state.fly) { place in
                                HStack(spacing: 4) {
                                    Button { hub.fly(to: place) } label: {
                                        HStack(spacing: 6) {
                                            TownMark(title: place.title, size: 14)
                                            Text(place.title).lineLimit(1)
                                            Text(FlyDestination.normalizedURL(place.url)?.host ?? "").font(.poke(7.5))
                                                .foregroundStyle(PokeUI.dim).lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(PokeMenuItemStyle(size: 10))
                                    Button { hub.mutate { $0.fly.removeAll { $0.id == place.id } } } label: {
                                        Image(systemName: "xmark").font(.system(size: 7, weight: .bold))
                                    }
                                    .buttonStyle(PokeMiniButtonStyle())
                                    .accessibilityLabel("Remove \(place.title)")
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(text: "New destination")
                    PoketchField(prompt: "github.com", text: $address, onSubmit: add)
                    PoketchField(prompt: "Name (optional)", text: $name, onSubmit: add)
                    Button("Add", action: add)
                        .buttonStyle(.game(PokeGameColors.run, compact: true))
                        .disabled(FlyDestination.normalizedURL(address) == nil)
                }
                .frame(width: 140)
            }
        }
    }

    private func add() {
        guard let url = FlyDestination.normalizedURL(address) else { return }
        let title = name.trimmingCharacters(in: .whitespaces).isEmpty ? FlyDestination.defaultTitle(for: url) : name
        hub.mutate { $0.fly.append(FlyDestination(title: title, url: url.absoluteString)) }
        address = ""
        name = ""
    }
}

// MARK: - App Bag

struct AppBagApp: View {
    @ObservedObject var hub: PoketchHub
    @State private var pocketID: UUID?
    @State private var asList = false
    @State private var newPocket = ""

    private var pocket: AppPocket? {
        hub.state.pockets.first { $0.id == pocketID } ?? hub.state.pockets.first
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                SectionLabel(text: "Pockets")
                ForEach(hub.state.pockets) { p in
                    Button { pocketID = p.id } label: {
                        HStack {
                            Text(p.name).lineLimit(1)
                            Spacer()
                            Text("\(p.apps.count)").foregroundStyle(PokeUI.dim)
                        }
                    }
                    .buttonStyle(PokeMenuItemStyle(size: 10, color: p.id == pocket?.id ? PokeUI.gold : PokeUI.text))
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    PoketchField(prompt: "New pocket", text: $newPocket, onSubmit: addPocket)
                    Button("Add", action: addPocket).buttonStyle(PokeMiniButtonStyle())
                }
            }
            .padding(8)
            .frame(width: 150)
            .frame(maxHeight: .infinity, alignment: .top)
            .gamePanel(tint: PokeUI.gold)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionLabel(text: pocket?.name ?? "Bag")
                    Spacer()
                    Button(asList ? "Grid" : "List") { asList.toggle() }.buttonStyle(PokeMiniButtonStyle())
                    Button("Put apps in") { addApps() }.buttonStyle(PokeMiniButtonStyle())
                    if let pocket {
                        Button("Toss pocket") { hub.mutate { $0.pockets.removeAll { $0.id == pocket.id } } }
                            .buttonStyle(PokeMiniButtonStyle())
                    }
                }
                if let pocket, !pocket.apps.isEmpty {
                    ScrollView {
                        if asList {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(pocket.apps, id: \.self) { path in
                                    Button { hub.launch(appAt: path) } label: {
                                        HStack(spacing: 6) {
                                            AppIcon(path: path, size: 15)
                                            Text(AppPocket.appName(path)).lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(PokeMenuItemStyle(size: 10))
                                    .contextMenu { removeButton(path, from: pocket) }
                                }
                            }
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 6)], spacing: 6) {
                                ForEach(pocket.apps, id: \.self) { path in
                                    Button { hub.launch(appAt: path) } label: {
                                        VStack(spacing: 2) {
                                            AppIcon(path: path, size: 30)
                                            Text(AppPocket.appName(path)).font(.poke(7.5)).foregroundStyle(PokeUI.text).lineLimit(1)
                                        }
                                        .frame(width: 52)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { removeButton(path, from: pocket) }
                                }
                            }
                        }
                    }
                } else {
                    Text("This pocket is empty. \"Put apps in\" picks apps from your Applications folder.")
                        .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    Spacer(minLength: 0)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .poketchCard()
        }
    }

    private func removeButton(_ path: String, from pocket: AppPocket) -> some View {
        Button("Remove \(AppPocket.appName(path))") {
            hub.mutate { s in
                if let i = s.pockets.firstIndex(where: { $0.id == pocket.id }) { s.pockets[i].apps.removeAll { $0 == path } }
            }
        }
    }

    private func addPocket() {
        let name = newPocket.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let new = AppPocket(name: name)
        hub.mutate { $0.pockets.append(new) }
        pocketID = new.id
        newPocket = ""
    }

    private func addApps() {
        let paths = hub.pickApps()
        guard !paths.isEmpty else { return }
        hub.mutate { s in
            if s.pockets.isEmpty { s.pockets.append(AppPocket(name: "Apps")) }
            let target = s.pockets.firstIndex { $0.id == pocketID } ?? 0
            for path in paths where !s.pockets[target].apps.contains(path) { s.pockets[target].apps.append(path) }
        }
    }
}
