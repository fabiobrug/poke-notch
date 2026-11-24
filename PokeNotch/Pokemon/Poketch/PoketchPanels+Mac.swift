//
//  PoketchPanels+Mac.swift
//  PokeNotch
//
//  The Mac as a battle: Mac HP (battery), Activity (CPU/memory), Fans (heat as
//  a status condition), Network, the Pokéwalker, Hypnosis (keyboard lock) and
//  the battle Weather.
//

import SwiftUI

// MARK: - Mac HP

struct MacHPApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: hub.system.battery.map { $0.charging ? "AT THE CENTER" : "IN BATTLE" } ?? "PLUGGED IN") {
            if let b = hub.system.battery {
                VStack(alignment: .leading, spacing: 8) {
                    // The battle HP box.
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("YOUR MAC").font(.poke(12))
                                .foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
                            Spacer()
                            if b.charging {
                                Text("CHARGING").font(.poke(8)).foregroundStyle(PokeUI.green)
                            }
                        }
                        HStack(spacing: 5) {
                            Text("HP").font(.poke(9)).foregroundStyle(PokeUI.ink)
                                .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                            HPBar(fraction: Double(b.percent) / 100, height: 7)
                        }
                        HStack {
                            Spacer()
                            Text("\(b.percent)/100").font(.poke(14)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        }
                    }
                    .padding(8)
                    .poketchCard(fill: PokeUI.panelAlt, radius: 6)
                    Text(MacHPRules.line(percent: b.percent, charging: b.charging))
                        .font(.poke(10)).foregroundStyle(PokeUI.text)
                    if let label = MacHPRules.timeLabel(minutes: b.minutesLeft) {
                        PoketchStat(label: b.charging ? "Full in" : "Time left", value: label)
                    } else if b.pluggedIn && !b.charging {
                        PoketchStat(label: "Power", value: "On the charger")
                    } else {
                        PoketchStat(label: "Time left", value: "Estimating…")
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text("This Mac runs on wall power. Its HP never drops!")
                    .font(.poke(10)).foregroundStyle(PokeUI.dim)
            }
        }
    }
}

// MARK: - Activity

struct ActivityApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let s = hub.system
        PoketchSplit(caption: WalkerPace.from(cpu: s.cpu) == .running ? "WORKING HARD" : "STEADY") {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    meter("CPU", s.cpu, color: PokeUI.red, detail: "\(Int((s.cpu * 100).rounded()))%")
                    meter("MEM", s.memoryFraction, color: PokeUI.blue,
                          detail: "\(NetMath.memory(Double(s.memoryUsed))) / \(NetMath.memory(Double(s.memoryTotal)))")
                    Text("\(hub.partnerName) \(WalkerPace.from(cpu: s.cpu).line)")
                        .font(.poke(9)).foregroundStyle(PokeUI.dim).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel(text: "Last minute")
                    CPUHistory(values: s.cpuHistory)
                        .frame(height: 70)
                }
                .frame(width: 150)
            }
        }
    }

    private func meter(_ label: String, _ value: Double, color: Color, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.poke(10)).foregroundStyle(PokeUI.text)
                Spacer()
                Text(detail).font(.poke(9.5)).foregroundStyle(PokeUI.text).lineLimit(1)
            }
            GameBar(fraction: value, colors: [color], height: 7)
        }
    }
}

/// CPU history as flat game bars.
private struct CPUHistory: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let count = 30
            let w = (geo.size.width - CGFloat(count - 1)) / CGFloat(count)
            let padded = Array(repeating: 0.0, count: max(0, count - values.count)) + values.suffix(count)
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(Array(padded.enumerated()), id: \.offset) { _, v in
                    Rectangle()
                        .fill(v > 0.55 ? PokeUI.red : (v > 0.2 ? PokeUI.gold : PokeUI.green))
                        .frame(width: max(1, w), height: max(1, geo.size.height * v))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 3).fill(PokeUI.ink.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.2), lineWidth: 1))
    }
}

// MARK: - Fans

struct FansApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let s = hub.system
        PoketchSplit(caption: "STATUS: \(s.heat.tag)") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    SectionLabel(text: "Heat")
                    Text(s.heat.tag).font(.poke(10)).foregroundStyle(PokeUI.text)
                        .padding(.horizontal, 5).frame(height: 16)
                        .background(RoundedRectangle(cornerRadius: 3).fill(heatColor(s.heat)))
                    Text(s.heat.line).font(.poke(9.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
                if s.fans.isEmpty {
                    Text("No fans to read on this Mac: it cools itself in silence, like a Pokémon resting.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(s.fans.enumerated()), id: \.offset) { i, rpm in
                        HStack(spacing: 8) {
                            LoopingPhase(period: max(0.25, 3 - min(2.7, rpm / 2500)), curve: .linear) { p in
                                Image(systemName: "fan.fill").font(.system(size: 16))
                                    .foregroundStyle(PokeUI.frame)
                                    .rotationEffect(.degrees(p * 360))
                            }
                            .frame(width: 22, height: 22)
                            Text("FAN \(i + 1)").font(.poke(10)).foregroundStyle(PokeUI.dim)
                            Text("\(Int(rpm)) RPM").font(.poke(16)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        }
                    }
                }
                Text("PokeNotch only reads the fans; macOS keeps control of them.")
                    .font(.poke(8)).foregroundStyle(PokeUI.dim)
                Spacer(minLength: 0)
            }
        }
    }

    private func heatColor(_ heat: HeatStatus) -> Color {
        switch heat {
        case .fine: PokeUI.green.opacity(0.7)
        case .warm: PokeUI.gold.opacity(0.75)
        case .hot, .burned: PokeUI.red.opacity(0.85)
        }
    }
}

// MARK: - Network

struct NetworkApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let s = hub.system
        PoketchSplit(caption: "LINK CABLE") {
            HStack(spacing: 14) {
                reading("DOWNLOAD", s.downPerSecond, symbol: "arrow.down", color: PokeUI.blue)
                Rectangle().fill(PokeUI.frame.opacity(0.12)).frame(width: 1)
                reading("UPLOAD", s.upPerSecond, symbol: "arrow.up", color: PokeUI.red)
            }
        }
    }

    private func reading(_ label: String, _ bps: Double, symbol: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 18, weight: .heavy)).foregroundStyle(color)
            Text(NetMath.speed(bps)).font(.poke(20)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.poke(9)).foregroundStyle(PokeUI.dim)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Pokéwalker

struct WalkerApp: View {
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore

    var body: some View {
        let team = game.teamMembers()
        let walker = team.first { $0.uuid == hub.state.walkerID } ?? game.activePokemon()
        let followers = Array(team.filter { $0.uuid != walker?.uuid }.prefix(2))
        let pace = WalkerPace.from(cpu: hub.system.cpu)
        let steps = game.liveTodayCharacters
        HStack(spacing: 10) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                ZStack(alignment: .topLeading) {
                    RouteScene(leader: walker, followers: followers, pace: pace, spriteSize: 66, date: context.date)
                    // The route sign.
                    HStack(spacing: 4) {
                        Text("ROUTE").font(.poke(8.5)).foregroundStyle(PokeUI.ink)
                        Text(TimeOfDay.at(context.date).rawValue.uppercased()).font(.poke(8.5)).foregroundStyle(PokeUI.ink.opacity(0.7))
                    }
                    .padding(.horizontal, 6).frame(height: 16)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xD9C9A3)))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(hex: 0x6B5A3A), lineWidth: 1.5))
                    .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .poketchCard(fill: .clear)

            // The device: who walks, the pace meter, and today's steps.
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("POKéWALKER").font(.poke(10)).foregroundStyle(PokeUI.gold)
                    Spacer()
                    Text(pace == .sitting ? "RESTING" : (pace == .walking ? "WALKING" : "RUNNING"))
                        .font(.poke(8)).foregroundStyle(paceColor(pace))
                }
                if team.count > 1 {
                    PoketchCycler(values: team.map(\.uuid), selection: Binding(
                        get: { walker?.uuid ?? team[0].uuid },
                        set: { id in hub.mutate { $0.walkerID = id } }
                    ), label: { id in team.first { $0.uuid == id }?.displayName.uppercased() ?? "?" }, width: 170)
                }
                Text("\(walker?.displayName ?? "Your partner") \(pace.line)")
                    .font(.poke(9)).foregroundStyle(PokeUI.text).fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
                paceMeter(pace, cpu: hub.system.cpu)
                Rectangle().fill(PokeUI.frame.opacity(0.1)).frame(height: 1)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("STEPS TODAY").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                        Text(steps.formatted()).font(.poke(15)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("WATTS").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                        Text("\(RouteWalk.watts(steps: steps))").font(.poke(15)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    }
                }
                Text("Every key you type is a step.").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                Spacer(minLength: 0)
            }
            .padding(9)
            .frame(width: 190)
            .frame(maxHeight: .infinity, alignment: .top)
            .poketchCard(fill: PokeUI.panelAlt)
        }
    }

    // REST / WALK / RUN, and the Mac's load with the two thresholds marked.
    private func paceMeter(_ pace: WalkerPace, cpu: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach([WalkerPace.sitting, .walking, .running], id: \.self) { p in
                    Text(p == .sitting ? "REST" : (p == .walking ? "WALK" : "RUN"))
                        .font(.poke(8)).foregroundStyle(p == pace ? PokeUI.ink : PokeUI.dim)
                        .frame(maxWidth: .infinity).frame(height: 15)
                        .background(RoundedRectangle(cornerRadius: 3).fill(p == pace ? paceColor(p) : PokeUI.ink.opacity(0.45)))
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    GameBar(fraction: cpu, colors: [paceColor(pace)], height: 5)
                    ForEach([0.2, 0.55], id: \.self) { mark in
                        Rectangle().fill(PokeUI.frame.opacity(0.7)).frame(width: 1, height: 11)
                            .offset(x: g.size.width * mark)
                    }
                }
            }
            .frame(height: 11)
            HStack {
                Text("MAC LOAD").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                Spacer()
                Text("\(Int((cpu * 100).rounded()))%").font(.poke(9)).foregroundStyle(PokeUI.text)
            }
        }
    }

    private func paceColor(_ pace: WalkerPace) -> Color {
        switch pace {
        case .sitting: PokeUI.green
        case .walking: PokeUI.blue
        case .running: PokeUI.gold
        }
    }
}

// MARK: - Hypnosis (keyboard lock)

struct HypnosisApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            PoketchSplit(caption: hub.lockEndsAt == nil ? "AWAKE" : "ASLEEP") {
                VStack(alignment: .leading, spacing: 7) {
                    if let end = hub.lockEndsAt {
                        Text("The keyboard and mouse are asleep.").font(.poke(12)).foregroundStyle(PokeUI.text)
                        Text("\(max(0, Int(end.timeIntervalSince(context.date))))s")
                            .font(.poke(30)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                        Text("Wipe away! They wake on their own, or press Esc three times.")
                            .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    } else {
                        Text("\(hub.partnerName) can use Hypnosis on your keyboard, trackpad and mouse so you can clean them without typing anything.")
                            .font(.poke(10)).foregroundStyle(PokeUI.text).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Text("SLEEP FOR").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                            PoketchCycler(values: [15, 30, 60, 90], selection: Binding(
                                get: { hub.state.lockSeconds },
                                set: { v in hub.mutate { $0.lockSeconds = v } }
                            ), label: { "\($0)s" }, width: 70)
                        }
                        Button("Use Hypnosis") { hub.hypnotize() }
                            .buttonStyle(.game(Color(hex: 0x7C5CC4), compact: true))
                        Text(hub.hasAccessibility
                             ? "Wakes early with Esc pressed three times."
                             : "Needs Accessibility access the first time (System Settings asks).")
                            .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Weather

struct WeatherApp: View {
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore
    @State private var city = ""

    var body: some View {
        PoketchSplit(caption: hub.state.weatherReport?.city.uppercased() ?? "WEATHER") {
            if let report = hub.state.weatherReport {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: report.weather.symbol).font(.system(size: 24)).foregroundStyle(PokeUI.gold)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(Int(report.temperature.rounded()))°C").font(.poke(24)).foregroundStyle(PokeUI.text).pokeTextShadow()
                                Text("Feels like \(Int(report.feelsLike.rounded()))°").font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                            }
                        }
                        Text(report.weather.title.uppercased()).font(.poke(10)).foregroundStyle(PokeUI.text)
                        Text(report.weather.battleLine).font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                            .fixedSize(horizontal: false, vertical: true)
                        if let line = matchup(report.weather) {
                            Text(line).font(.poke(9)).foregroundStyle(PokeUI.gold).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 5) {
                        SectionLabel(text: "Next days")
                        ForEach(report.days.prefix(4), id: \.date) { day in
                            HStack(spacing: 6) {
                                Text(day.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                                    .font(.poke(9)).foregroundStyle(PokeUI.dim).frame(width: 32, alignment: .leading)
                                Image(systemName: PokeWeather.from(code: day.code).symbol).font(.system(size: 10))
                                    .foregroundStyle(PokeUI.text).frame(width: 16)
                                Text("\(Int(day.high.rounded()))° / \(Int(day.low.rounded()))°").font(.poke(9.5)).foregroundStyle(PokeUI.text)
                            }
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: 4) {
                            PoketchField(prompt: "City", text: $city, onSubmit: setCity)
                            Button("Set", action: setCity).buttonStyle(PokeMiniButtonStyle())
                        }
                    }
                    .frame(width: 150)
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Battle weather")
                    Text("Type your city to see today's weather the way battles show it, with the feels-like temperature and the next days.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        PoketchField(prompt: "São Paulo", text: $city, onSubmit: setCity)
                            .frame(width: 180)
                        Button(hub.weatherBusy ? "Looking…" : "Set city", action: setCity)
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                            .disabled(hub.weatherBusy)
                    }
                    if let error = hub.weatherError {
                        Text(error).font(.poke(9)).foregroundStyle(PokeUI.red)
                    }
                    Text("Forecast by Open-Meteo. Only the city name is sent.")
                        .font(.poke(8)).foregroundStyle(PokeUI.dim)
                }
            }
        }
    }

    private func setCity() {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        hub.setWeatherCity(trimmed)
        city = ""
    }

    private func matchup(_ weather: PokeWeather) -> String? {
        guard let favored = weather.favoredType, let mon = game.activePokemon() else { return nil }
        return mon.types.contains(favored)
            ? "\(mon.displayName) loves this weather!"
            : nil
    }
}
