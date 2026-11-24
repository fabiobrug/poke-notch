//
//  PoketchPanels+Time.swift
//  PokeNotch
//
//  The app router plus the time apps: Watch, Stopwatch, Timer, Pomodoro,
//  Countdown, Time EXP and Calendar.
//

import EventKit
import SwiftUI

/// One open Pokétch app, filling the area under the header.
struct PoketchAppScreen: View {
    let app: PoketchApp
    @ObservedObject var hub: PoketchHub

    var body: some View {
        Group {
            switch app {
            case .watch: WatchApp(hub: hub)
            case .stopwatch: StopwatchApp(hub: hub)
            case .kitchenTimer: KitchenTimerApp(hub: hub)
            case .pomodoro: PomodoroApp(hub: hub)
            case .countdown: CountdownApp(hub: hub)
            case .timeExp: TimeExpApp()
            case .calendar: CalendarApp()
            case .quests: QuestsApp(hub: hub)
            case .memo: MemoApp(hub: hub)
            case .radio: RadioApp()
            case .github: GitHubApp(hub: hub)
            case .claude: ClaudeApp(hub: hub)
            case .fieldMoves: FieldMovesApp(hub: hub)
            case .fly: FlyApp(hub: hub)
            case .appBag: AppBagApp(hub: hub)
            case .macHP: MacHPApp(hub: hub)
            case .activity: ActivityApp(hub: hub)
            case .fans: FansApp(hub: hub)
            case .network: NetworkApp(hub: hub)
            case .walker: WalkerApp(hub: hub)
            case .hypnosis: HypnosisApp(hub: hub)
            case .weather: WeatherApp(hub: hub)
            case .dowsing: DowsingApp(hub: hub)
            case .itemStorage: ItemStorageApp(hub: hub)
            case .linkTrade: LinkTradeApp(hub: hub)
            case .snap: SnapApp(hub: hub)
            case .copycat: CopycatApp(hub: hub)
            case .sketch: SketchApp(hub: hub)
            case .emotes: EmotesApp(hub: hub)
            case .freshWater: FreshWaterApp(hub: hub)
            case .converter: ConverterApp(hub: hub)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            hub.message = nil
            hub.refresh([app], force: true)
        }
    }
}

/// The usual app layout: the partner on the left, the app's window on the right.
struct PoketchSplit<Content: View>: View {
    var partnerSize: CGFloat = 54
    var caption: String?
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 4) {
                Spacer(minLength: 0)
                PoketchPartner(size: partnerSize)
                if let caption {
                    Text(caption).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 84)
            .frame(maxHeight: .infinity)
            .gamePanel(tint: PokeUI.blue)
            content
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .poketchCard()
        }
    }
}

// MARK: - Watch

private struct WatchApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            PoketchSplit(caption: TimeOfDay.at(now).rawValue.uppercased()) {
                HStack(spacing: 14) {
                    VStack(spacing: 6) {
                        if hub.state.analogWatch {
                            AnalogFace(date: now, zone: .current).frame(width: 92, height: 92)
                        } else {
                            Text(ClockFormat.time(now)).font(.poke(38)).foregroundStyle(PokeUI.text).pokeTextShadow()
                            Text(ClockFormat.time(now, seconds: true).suffix(2)).font(.poke(12)).foregroundStyle(PokeUI.dim)
                        }
                        Button(hub.state.analogWatch ? "Digital" : "Analog") {
                            hub.mutate { $0.analogWatch.toggle() }
                        }
                        .buttonStyle(PokeMiniButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                    Rectangle().fill(PokeUI.frame.opacity(0.12)).frame(width: 1)
                    otherCity(now: now)
                        .frame(width: 150)
                }
            }
        }
    }

    private func otherCity(now: Date) -> some View {
        let city = hub.state.watchCity
        let zone = TimeZone(identifier: city.timeZone) ?? .current
        return VStack(spacing: 6) {
            SectionLabel(text: "Faraway city")
            PoketchCycler(values: WorldCity.catalog, selection: Binding(
                get: { hub.state.watchCity },
                set: { new in hub.mutate { $0.watchCity = new } }
            ), label: { $0.name.uppercased() }, width: 146)
            if hub.state.analogWatch {
                AnalogFace(date: now, zone: zone).frame(width: 54, height: 54)
            } else {
                Text(ClockFormat.time(now, zone: zone)).font(.poke(24)).foregroundStyle(PokeUI.text).pokeTextShadow()
            }
            Text(city.offsetLabel(from: .current, at: now)).font(.poke(9)).foregroundStyle(PokeUI.dim)
        }
    }
}

/// The Pokétch's analog watch face: flat dial, ticks, three hands.
private struct AnalogFace: View {
    let date: Date
    let zone: TimeZone

    var body: some View {
        let a = ClockFormat.handAngles(date, zone: zone)
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2
            ZStack {
                Circle().fill(PokeUI.panelAlt)
                Circle().strokeBorder(PokeUI.frame, lineWidth: 2)
                ForEach(0..<12, id: \.self) { i in
                    Rectangle().fill(PokeUI.frame.opacity(i % 3 == 0 ? 0.9 : 0.35))
                        .frame(width: i % 3 == 0 ? 2 : 1, height: r * (i % 3 == 0 ? 0.18 : 0.1))
                        .offset(y: -r * 0.8)
                        .rotationEffect(.degrees(Double(i) * 30))
                }
                hand(length: r * 0.5, width: 3, angle: a.hour, color: PokeUI.text)
                hand(length: r * 0.72, width: 2, angle: a.minute, color: PokeUI.text)
                hand(length: r * 0.78, width: 1, angle: a.second, color: PokeUI.red)
                Circle().fill(PokeUI.red).frame(width: 5, height: 5)
            }
            .frame(width: r * 2, height: r * 2)
        }
    }

    private func hand(length: CGFloat, width: CGFloat, angle: Double, color: Color) -> some View {
        Capsule().fill(color)
            .frame(width: width, height: length)
            .offset(y: -length / 2)
            .rotationEffect(.degrees(angle))
    }
}

// MARK: - Stopwatch

private struct StopwatchApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let sw = hub.state.stopwatch
        PoketchSplit(caption: sw.isRunning ? "RUNNING" : (sw.elapsed(now: Date()) > 0 ? "PAUSED" : "READY")) {
            HStack(spacing: 12) {
                VStack(spacing: 8) {
                    TimelineView(.animation(minimumInterval: 0.1, paused: !sw.isRunning)) { context in
                        Text(ClockFormat.duration(sw.elapsed(now: context.date), tenths: true))
                            .font(.poke(30)).foregroundStyle(PokeUI.text).pokeTextShadow()
                            .monospacedDigit()
                    }
                    HStack(spacing: 8) {
                        Button(sw.isRunning ? "Pause" : "Start") {
                            hub.mutate { sw.isRunning ? $0.stopwatch.pause(now: Date()) : $0.stopwatch.start(now: Date()) }
                        }
                        .buttonStyle(.game(sw.isRunning ? PokeGameColors.run : PokeGameColors.pokemon, compact: true))
                        Button("Lap") { hub.mutate { $0.stopwatch.lap(now: Date()) } }
                            .buttonStyle(.gameSecondary(compact: true))
                            .disabled(!sw.isRunning)
                        Button("Reset") { hub.mutate { $0.stopwatch.reset() } }
                            .buttonStyle(.gameSecondary(compact: true))
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "Laps")
                    if sw.laps.isEmpty {
                        Text("Press Lap while it runs.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                    }
                    let durations = sw.lapDurations
                    let fastest = durations.min()
                    ForEach(Array(durations.enumerated().reversed().prefix(5)), id: \.offset) { i, d in
                        PoketchStat(label: "Lap \(i + 1)", value: ClockFormat.duration(d, tenths: true),
                                    color: durations.count > 1 && d == fastest ? PokeUI.green : PokeUI.text)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: 130)
            }
        }
    }
}

// MARK: - Kitchen timer

private struct KitchenTimerApp: View {
    @ObservedObject var hub: PoketchHub
    private let presets: [Double] = [1, 3, 5, 10, 15, 25, 45]

    var body: some View {
        let timer = hub.state.timer
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let now = context.date
            HStack(spacing: 10) {
                ZStack {
                    PoketchRing(fraction: timer.fractionLeft(now: now), color: PokeUI.red, lineWidth: 6)
                    VStack(spacing: 0) {
                        PoketchPartner(size: 46, idle: timer.isRunning)
                        Text(ClockFormat.duration(timer.remaining(now: now)))
                            .font(.poke(15)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    }
                    .padding(.top, 4)
                }
                .frame(width: 124, height: 124)
                .frame(width: 140)
                .frame(maxHeight: .infinity)
                .gamePanel(tint: PokeUI.red)
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Set the timer")
                    HStack(spacing: 4) {
                        ForEach(presets, id: \.self) { m in
                            Button("\(Int(m))m") { hub.mutate { $0.timer.set(minutes: m) } }
                                .buttonStyle(PokeMiniButtonStyle())
                        }
                    }
                    HStack(spacing: 6) {
                        Button("-1m") { adjust(-1) }.buttonStyle(PokeMiniButtonStyle())
                        Text("\(Int(timer.duration / 60)) min").font(.poke(11)).foregroundStyle(PokeUI.text)
                        Button("+1m") { adjust(1) }.buttonStyle(PokeMiniButtonStyle())
                    }
                    HStack(spacing: 8) {
                        Button(timer.isRunning ? "Pause" : (timer.isPaused ? "Resume" : "Start")) {
                            hub.mutate { timer.isRunning ? $0.timer.pause(now: Date()) : $0.timer.start(now: Date()) }
                        }
                        .buttonStyle(.game(timer.isRunning ? PokeGameColors.run : PokeGameColors.fight, compact: true))
                        Button("Reset") { hub.mutate { $0.timer.reset() } }
                            .buttonStyle(.gameSecondary(compact: true))
                    }
                    Text("When it ends, \(hub.partnerName) calls out to you.")
                        .font(.poke(9)).foregroundStyle(PokeUI.dim).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .poketchCard()
            }
        }
    }

    private func adjust(_ minutes: Double) {
        let current = hub.state.timer.duration / 60
        hub.mutate { $0.timer.set(minutes: min(180, max(1, current + minutes))) }
    }
}

// MARK: - Pomodoro

private struct PomodoroApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let p = hub.state.pomodoro
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let now = context.date
            HStack(spacing: 10) {
                ZStack {
                    PoketchRing(fraction: p.fractionLeft(now: now),
                                color: p.phase == .focus ? PokeUI.red : PokeUI.green, lineWidth: 6)
                    VStack(spacing: 0) {
                        PoketchPartner(size: 44, idle: p.isRunning)
                        Text(ClockFormat.duration(p.remaining(now: now)))
                            .font(.poke(15)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    }
                    .padding(.top, 4)
                }
                .frame(width: 124, height: 124)
                .frame(width: 140)
                .frame(maxHeight: .infinity)
                .gamePanel(tint: PokeUI.red)
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        SectionLabel(text: p.phase.label)
                        Spacer()
                        Text("TODAY \(p.cyclesToday(now: now))").font(.poke(9)).foregroundStyle(PokeUI.gold)
                    }
                    HStack(spacing: 4) {
                        ForEach(0..<max(1, p.setLength), id: \.self) { i in
                            PokeBallMark(filled: i < p.doneInSet % max(1, p.setLength) || (p.phase == .longBreak && p.doneInSet > 0), size: 12)
                        }
                        Text(p.phase == .focus ? "Focus blocks this set" : "Break: \(hub.partnerName) rests at the Center.")
                            .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                    }
                    HStack(spacing: 8) {
                        Button(p.isRunning ? "Pause" : "Start") {
                            hub.mutate { p.isRunning ? $0.pomodoro.pause(now: Date()) : $0.pomodoro.start(now: Date()) }
                        }
                        .buttonStyle(.game(p.isRunning ? PokeGameColors.run : PokeGameColors.fight, compact: true))
                        Button("Skip") { hub.mutate { $0.pomodoro.skip(now: Date()) } }
                            .buttonStyle(.gameSecondary(compact: true))
                        Button("Reset") { hub.mutate { $0.pomodoro.reset() } }
                            .buttonStyle(.gameSecondary(compact: true))
                    }
                    HStack(spacing: 6) {
                        minutes("FOCUS", [15, 20, 25, 30, 45, 50], \.focusMinutes)
                        minutes("SHORT", [3, 5, 10], \.shortMinutes)
                        minutes("LONG", [10, 15, 20, 30], \.longMinutes)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .poketchCard()
            }
        }
    }

    private func minutes(_ label: String, _ options: [Int], _ key: WritableKeyPath<PomodoroState, Int>) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.poke(7.5)).foregroundStyle(PokeUI.dim)
            PoketchCycler(values: options, selection: Binding(
                get: { hub.state.pomodoro[keyPath: key] },
                set: { v in hub.mutate { $0.pomodoro[keyPath: key] = v } }
            ), label: { "\($0)m" }, width: 62)
        }
    }
}

// MARK: - Countdown

private struct CountdownApp: View {
    @ObservedObject var hub: PoketchHub
    @State private var title = ""
    @State private var date = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()

    var body: some View {
        let now = Date()
        PoketchSplit(caption: "BIG DAYS") {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    if hub.state.countdowns.isEmpty {
                        Text("No big days yet. Add one on the right: a trip, a launch, a birthday…")
                            .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    }
                    ForEach(hub.state.countdowns.sorted { $0.date < $1.date }.prefix(5)) { event in
                        let days = CountdownRules.daysUntil(event.date, now: now)
                        HStack(spacing: 6) {
                            Text(days >= 0 ? "\(days)" : "-\(-days)")
                                .font(.poke(16)).foregroundStyle(days == 0 ? PokeUI.gold : PokeUI.text).pokeTextShadow()
                                .frame(width: 44, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(event.title).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
                                Text("\(CountdownRules.label(days: days)) · \(event.date.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Button { hub.mutate { $0.countdowns.removeAll { $0.id == event.id } } } label: {
                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                            }
                            .buttonStyle(PokeMiniButtonStyle())
                            .accessibilityLabel("Remove \(event.title)")
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(text: "New big day")
                    PoketchField(prompt: "What's the day?", text: $title, onSubmit: add)
                    DatePicker("", selection: $date, displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.field).font(.poke(10))
                    Button("Add", action: add)
                        .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .frame(width: 150)
            }
        }
    }

    private func add() {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        hub.mutate { $0.countdowns.append(CountdownEvent(title: text, date: date)) }
        title = ""
    }
}

// MARK: - Time EXP

private struct TimeExpApp: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let p = TimeProgress.at(context.date)
            PoketchSplit(caption: "EXP OF TIME") {
                VStack(alignment: .leading, spacing: 15) {
                    row("DAY", p.day, detail: context.date.formatted(.dateTime.weekday(.wide)))
                    row("WEEK", p.week, detail: "Week \(Calendar.current.component(.weekOfYear, from: context.date))")
                    row("MONTH", p.month, detail: context.date.formatted(.dateTime.month(.wide)))
                    row("YEAR", p.year, detail: "\(Calendar.current.component(.year, from: context.date))")
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func row(_ label: String, _ value: Double, detail: String) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.poke(10)).foregroundStyle(PokeUI.text).frame(width: 52, alignment: .leading)
            ExpStrip(fraction: value, height: 6)
            Text("\(Int((value * 100).rounded(.down)))%").font(.poke(10)).foregroundStyle(PokeUI.text)
                .frame(width: 38, alignment: .trailing)
            Text(detail).font(.poke(8.5)).foregroundStyle(PokeUI.dim).frame(width: 82, alignment: .leading).lineLimit(1)
        }
    }
}

// MARK: - Calendar

private struct CalendarApp: View {
    @EnvironmentObject private var calendar: CalendarService

    var body: some View {
        let now = Date()
        PoketchSplit(caption: now.formatted(.dateTime.weekday(.wide)).uppercased()) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    Text(now.formatted(.dateTime.month(.abbreviated)).uppercased())
                        .font(.poke(10)).foregroundStyle(PokeUI.text)
                        .frame(maxWidth: .infinity).frame(height: 16)
                        .background(PokeUI.red)
                    Text("\(Calendar.current.component(.day, from: now))")
                        .font(.poke(34)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: 70, height: 70)
                .poketchCard(fill: PokeUI.panelAlt, radius: 5)
                VStack(alignment: .leading, spacing: 4) {
                    if calendar.authorizationStatus != .fullAccess {
                        Text("Connect your calendar to see today's events here.")
                            .font(.poke(10)).foregroundStyle(PokeUI.dim)
                        Button("Connect Calendar") { calendar.requestAccess() }
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                    } else {
                        SectionLabel(text: "Coming up")
                        let upcoming = calendar.events.filter { $0.endDate > now }.prefix(5)
                        if upcoming.isEmpty {
                            Text("Nothing else today. \(nextLine)").font(.poke(10)).foregroundStyle(PokeUI.dim)
                        }
                        ForEach(Array(upcoming), id: \.id) { event in
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color(red: event.accent.red, green: event.accent.green, blue: event.accent.blue))
                                    .frame(width: 3, height: 14)
                                Text(event.isAllDay ? "ALL DAY" : ClockFormat.time(event.startDate))
                                    .font(.poke(9)).foregroundStyle(event.startDate <= now ? PokeUI.gold : PokeUI.dim)
                                    .frame(width: 46, alignment: .leading)
                                Text(event.title).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var nextLine: String {
        guard let next = calendar.nextUpcomingEvent() else { return "" }
        return "Next: \(next.title), \(next.startDate.formatted(date: .abbreviated, time: .shortened))."
    }
}
