//
//  PoketchTiles.swift
//  PokeNotch
//
//  The live tiles on the Pokétch dock: a square tile shows one thing, a wide
//  tile shows a little more. Title small and dim, the reading in the game font.
//

import EventKit
import SwiftUI

struct PoketchTile: View {
    let app: PoketchApp
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore
    @EnvironmentObject private var calendar: CalendarService
    @EnvironmentObject private var nowPlaying: NowPlayingService

    /// Apps whose reading changes every second.
    private var ticks: Bool {
        switch app {
        case .watch, .stopwatch, .kitchenTimer, .pomodoro, .hypnosis: true
        default: false
        }
    }

    var body: some View {
        Group {
            if ticks {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(now: context.date)
                }
            } else {
                content(now: Date())
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text(app.title.uppercased())
                    .font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                badge(now: now)
            }
            reading(now: now)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: Small corner badge

    @ViewBuilder
    private func badge(now: Date) -> some View {
        switch app {
        case .dowsing where hub.dowsingNew > 0:
            Text("\(min(99, hub.dowsingNew)) NEW").font(.poke(7)).foregroundStyle(PokeUI.ink)
                .padding(.horizontal, 2).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
        case .github where (hub.github?.waiting.count ?? 0) > 0:
            Text("\(hub.github?.waiting.count ?? 0)!").font(.poke(7.5)).foregroundStyle(PokeUI.red)
        case .fans:
            Text(hub.system.heat.tag).font(.poke(7)).foregroundStyle(heatColor)
        case .claude where hub.claude?.weekly.runsOutAt != nil:
            Text("!").font(.poke(8)).foregroundStyle(PokeUI.red)
        case .claude:
            if let top = hub.claude?.weekly.byModel.first?.name {
                Text(top).font(.poke(6.5)).foregroundStyle(TypePalette.color(ClaudeUsageRules.moveType(top)))
            }
        default:
            EmptyView()
        }
    }

    private var heatColor: Color {
        switch hub.system.heat {
        case .fine: PokeUI.green
        case .warm: PokeUI.gold
        case .hot, .burned: PokeUI.red
        }
    }

    // MARK: Readings

    @ViewBuilder
    private func reading(now: Date) -> some View {
        let s = hub.state
        switch app {
        case .watch:
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                big(ClockFormat.time(now))
                if let zone = TimeZone(identifier: s.watchCity.timeZone) {
                    small("\(cityShort(s.watchCity.name)) \(ClockFormat.time(now, zone: zone))")
                }
            }
        case .stopwatch:
            big(ClockFormat.duration(s.stopwatch.elapsed(now: now)), size: 11, color: s.stopwatch.isRunning ? PokeUI.text : PokeUI.dim)
        case .kitchenTimer:
            HStack(spacing: 6) {
                PoketchRing(fraction: s.timer.fractionLeft(now: now), color: PokeUI.red, lineWidth: 3)
                    .frame(width: 18, height: 18)
                big(ClockFormat.duration(s.timer.remaining(now: now)), color: s.timer.isRunning ? PokeUI.text : PokeUI.dim)
            }
        case .pomodoro:
            HStack(spacing: 5) {
                big(ClockFormat.duration(s.pomodoro.remaining(now: now)), color: s.pomodoro.isRunning ? PokeUI.text : PokeUI.dim)
                VStack(alignment: .leading, spacing: 1) {
                    small(s.pomodoro.phase == .focus ? "FOCUS" : "BREAK")
                    HStack(spacing: 1.5) {
                        ForEach(0..<max(1, s.pomodoro.setLength), id: \.self) { i in
                            PokeBallMark(filled: i < s.pomodoro.doneInSet % max(1, s.pomodoro.setLength)
                                            || (s.pomodoro.doneInSet > 0 && s.pomodoro.doneInSet % max(1, s.pomodoro.setLength) == 0 && s.pomodoro.phase == .longBreak),
                                         size: 6)
                        }
                    }
                }
            }
        case .countdown:
            if let next = CountdownRules.next(s.countdowns, now: now) {
                let days = CountdownRules.daysUntil(next.date, now: now)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    big(days >= 0 ? "\(days)" : "\(-days)", color: days == 0 ? PokeUI.gold : PokeUI.text)
                    small(days == 0 ? "TODAY" : (days > 0 ? "DAYS" : "AGO"))
                    small(next.title).lineLimit(1)
                }
            } else {
                small("Set a big day")
            }
        case .timeExp:
            let p = TimeProgress.at(now)
            VStack(spacing: 2) {
                miniBar("D", p.day)
                miniBar("Y", p.year)
            }
        case .calendar:
            HStack(spacing: 5) {
                VStack(spacing: 0) {
                    Text(monthShort(now)).font(.poke(6.5)).foregroundStyle(PokeUI.red)
                    Text("\(Calendar.current.component(.day, from: now))").font(.poke(12)).foregroundStyle(PokeUI.text)
                }
                .frame(width: 24)
                if let next = calendar.nextUpcomingEvent() {
                    VStack(alignment: .leading, spacing: 0) {
                        small(ClockFormat.time(next.startDate))
                        Text(next.title).font(.poke(8.5)).foregroundStyle(PokeUI.text).lineLimit(1)
                    }
                } else {
                    small(calendar.authorizationStatus == .fullAccess ? "No more events" : "Connect calendar")
                }
            }
        case .quests:
            if let first = hub.quests.first {
                VStack(alignment: .leading, spacing: 0) {
                    small(hub.quests.count == 1 ? "1 QUEST" : "\(hub.quests.count) QUESTS")
                    Text(first.title).font(.poke(8.5)).foregroundStyle(PokeUI.text).lineLimit(1)
                }
            } else {
                small(hub.questsAccess ? "All quests done!" : "Open Reminders")
            }
        case .memo:
            Text(s.memo.isEmpty ? "Write a memo…" : s.memo)
                .font(.poke(8.5)).foregroundStyle(s.memo.isEmpty ? PokeUI.dim : PokeUI.text)
                .lineLimit(2)
        case .radio:
            if let track = nowPlaying.track {
                VStack(alignment: .leading, spacing: 0) {
                    Text(track.title).font(.poke(8.5)).foregroundStyle(PokeUI.text).lineLimit(1)
                    small(track.isPlaying ? track.artist : "PAUSED")
                }
            } else {
                small("No music on air")
            }
        case .macHP:
            if let b = hub.system.battery {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("HP").font(.poke(7)).foregroundStyle(PokeUI.gold)
                        HPBar(fraction: Double(b.percent) / 100, height: 4)
                    }
                    small("\(b.percent)/100" + (b.charging ? " +" : ""))
                }
            } else {
                small("No battery")
            }
        case .activity:
            VStack(spacing: 2) {
                miniBar("C", hub.system.cpu, color: PokeUI.red)
                miniBar("M", hub.system.memoryFraction, color: PokeUI.blue)
            }
        case .fans:
            if let rpm = hub.system.fans.first {
                big("\(Int(rpm))", size: 10.5)
            } else {
                small("No fans")
            }
        case .network:
            VStack(alignment: .leading, spacing: 0) {
                Text("D " + NetMath.size(hub.system.downPerSecond)).font(.poke(7.5)).foregroundStyle(PokeUI.text)
                Text("U " + NetMath.size(hub.system.upPerSecond)).font(.poke(7.5)).foregroundStyle(PokeUI.dim)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        case .sketch:
            HStack(spacing: 3) {
                if s.colors.isEmpty { small("Pick a color") }
                ForEach(s.colors.prefix(5), id: \.self) { hex in
                    swatch(hex, size: 13)
                }
            }
        case .copycat:
            big(s.copycatEnabled ? "\(hub.clips.count)" : "OFF", size: 11, color: s.copycatEnabled ? PokeUI.text : PokeUI.dim)
        case .emotes:
            HStack(spacing: 3) {
                ForEach(Emote.ranked(uses: s.emoteUses).prefix(4), id: \.self) { emote in
                    EmoteBubble(emote: emote, size: 16)
                }
            }
        case .snap:
            if !s.snapEnabled {
                small("Show screenshots")
            } else if let first = hub.snaps.first {
                HStack(spacing: 4) {
                    FileThumbnail(url: first.url, size: 22)
                    small(hub.snaps.count == 1 ? "1 SNAP" : "\(hub.snaps.count) SNAPS")
                }
            } else {
                small("No snaps yet")
            }
        case .dowsing:
            if !s.dowsingEnabled {
                small("Start dowsing")
            } else if let first = hub.dowsingFiles.first {
                Text(first.name).font(.poke(8.5)).foregroundStyle(PokeUI.text).lineLimit(1)
            } else {
                small("Nothing here")
            }
        case .itemStorage:
            HStack(spacing: 4) {
                big("\(s.storage.count)", size: 11)
                small(s.storage.count == 1 ? "ITEM" : "ITEMS")
            }
        case .linkTrade:
            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 11, weight: .bold))
                .foregroundStyle(PokeUI.blue)
        case .fieldMoves:
            big("\(s.fieldMoves.count)", size: 11, color: s.fieldMoves.isEmpty ? PokeUI.dim : PokeUI.text)
        case .fly:
            HStack(spacing: 3) {
                if s.fly.isEmpty { small("Add a site") }
                ForEach(s.fly.prefix(4)) { place in
                    TownMark(title: place.title, size: 16)
                }
            }
        case .appBag:
            HStack(spacing: 3) {
                let apps = s.pockets.flatMap(\.apps)
                if apps.isEmpty { small("Pack some apps") }
                ForEach(apps.prefix(4), id: \.self) { path in
                    AppIcon(path: path, size: 18)
                }
            }
        case .freshWater:
            let today = WaterRules.today(s.water, now: now)
            HStack(spacing: 4) {
                Image(systemName: "drop.fill").font(.system(size: 9)).foregroundStyle(PokeUI.blue)
                big("\(today)/\(s.waterGoal)", size: 11, color: today >= s.waterGoal ? PokeUI.green : PokeUI.text)
            }
        case .converter:
            let value = Double(s.converterValue.replacingOccurrences(of: ",", with: ".")) ?? 0
            let result = UnitConversion.convert(value, from: s.converterFrom, to: s.converterTo)
            Text("\(UnitConversion.format(value)) \(s.converterFrom.symbol) = \(result.map(UnitConversion.format) ?? "—") \(s.converterTo.symbol)")
                .font(.poke(8.5)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.6)
        case .hypnosis:
            if let end = hub.lockEndsAt {
                big("\(max(0, Int(end.timeIntervalSince(now))))s", size: 11, color: PokeUI.gold)
            } else {
                Image(systemName: "moon.zzz.fill").font(.system(size: 11)).foregroundStyle(PokeUI.dim)
            }
        case .walker:
            HStack(spacing: 4) {
                let mon = walker
                SpriteImage(path: mon?.spriteLocalPath, size: 22, trimmed: true, grounded: true)
                small(WalkerPace.from(cpu: hub.system.cpu).rawValue.uppercased())
            }
        case .claude:
            if let c = hub.claude {
                let w = c.weekly
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("PP").font(.poke(7)).foregroundStyle(PokeUI.gold)
                        HPBar(fraction: w.ppLeft, height: 4)
                        Text("\(Int((w.ppLeft * 100).rounded()))").font(.poke(8)).foregroundStyle(PokeUI.text)
                    }
                    if let out = w.runsOutAt {
                        Text("Empty \(ClaudeUsageRules.weekdayNames[Calendar.current.component(.weekday, from: out) - 1]) \(ClockFormat.time(out))!")
                            .font(.poke(7.5)).foregroundStyle(PokeUI.red).lineLimit(1)
                    } else if let reset = w.resetsAt {
                        small("Restores in \(max(0, reset.timeIntervalSince(now)).shortCountdown)")
                    } else {
                        small("This week: \(ClaudeUsageRules.compact(w.used))")
                    }
                }
            } else {
                small(hub.claudeMissing ? "No Claude logs" : "Reading…")
            }
        case .github:
            if let board = hub.github {
                VStack(alignment: .leading, spacing: 0) {
                    small("\(board.waiting.count) WAITING  \(board.mine.count) YOURS")
                    if let total = board.contributions { small("\(total) contributions") }
                }
            } else {
                small(hub.githubConnected ? "Checking…" : "Connect GitHub")
            }
        case .weather:
            if let report = s.weatherReport {
                HStack(spacing: 5) {
                    Image(systemName: report.weather.symbol).font(.system(size: 11)).foregroundStyle(PokeUI.gold)
                    big("\(Int(report.temperature.rounded()))°", size: 12)
                    small(report.weather.title).lineLimit(1)
                }
            } else {
                small("Set your city")
            }
        }
    }

    private var walker: OwnedPokemon? {
        if let id = hub.state.walkerID, let mon = game.teamMembers().first(where: { $0.uuid == id }) { return mon }
        return game.activePokemon()
    }

    // MARK: Bits

    private func big(_ text: String, size: CGFloat = 12, color: Color = PokeUI.text) -> some View {
        Text(text).font(.poke(size)).foregroundStyle(color).pokeTextShadow()
            .lineLimit(1).minimumScaleFactor(0.6)
    }

    private func small(_ text: String) -> some View {
        Text(text).font(.poke(7.5)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.7)
    }

    private func miniBar(_ label: String, _ value: Double, color: Color = PokeUI.blue) -> some View {
        HStack(spacing: 3) {
            Text(label).font(.poke(6.5)).foregroundStyle(PokeUI.dim).frame(width: 7)
            GameBar(fraction: value, colors: [color], height: 3)
            Text("\(Int((value * 100).rounded()))").font(.poke(6.5)).foregroundStyle(PokeUI.dim).frame(width: 15, alignment: .trailing)
        }
    }

    private func swatch(_ hex: String, size: CGFloat) -> some View {
        let c = ColorHex.components(hex) ?? (0, 0, 0)
        return RoundedRectangle(cornerRadius: 2).fill(Color(red: c.r, green: c.g, blue: c.b))
            .frame(width: size, height: size)
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(PokeUI.frame.opacity(0.4), lineWidth: 1))
    }

    private func cityShort(_ name: String) -> String {
        String(name.uppercased().prefix(3))
    }

    private func monthShort(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM"
        return f.string(from: date).uppercased()
    }
}

// MARK: - Small shared drawings

/// A game emotion balloon (white bubble with a drawn mark) — the UI stays emoji-free.
struct EmoteBubble: View {
    let emote: Emote
    var size: CGFloat = 22
    var skinTone = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3).fill(PokeUI.panelAlt)
            RoundedRectangle(cornerRadius: size * 0.3).strokeBorder(PokeUI.frame.opacity(0.45), lineWidth: max(1, size * 0.05))
            mark
        }
        .frame(width: size, height: size * 0.86)
        .accessibilityLabel(emote.name.capitalized)
    }

    @ViewBuilder
    private var mark: some View {
        let symbol: (String, Color) = switch emote {
        case .heart: ("heart.fill", PokeUI.red)
        case .joy: ("face.smiling.inverse", Color(hex: 0xD99A1E))
        case .laugh: ("mouth.fill", Color(hex: 0xD99A1E))
        case .note: ("music.note", PokeUI.blue)
        case .exclaim: ("exclamationmark", PokeUI.red)
        case .question: ("questionmark", PokeUI.blue)
        case .sweat: ("drop.fill", PokeUI.blue)
        case .anger: ("burst.fill", PokeUI.red)
        case .sleepy: ("zzz", PokeUI.dim)
        case .sparkle: ("sparkles", Color(hex: 0xD99A1E))
        case .fire: ("flame.fill", Color(hex: 0xE5662D))
        case .thumbsUp: ("hand.thumbsup.fill", skin)
        case .clap: ("hands.clap.fill", skin)
        case .wave: ("hand.wave.fill", skin)
        case .party: ("party.popper.fill", Color(hex: 0xB0569A))
        case .eyes: ("eyes", PokeUI.text)
        case .check: ("checkmark", PokeUI.green)
        case .cross: ("xmark", PokeUI.red)
        case .star: ("star.fill", Color(hex: 0xD99A1E))
        case .coffee: ("cup.and.saucer.fill", Color(hex: 0xB98A5E))
        }
        Image(systemName: symbol.0).font(.system(size: size * 0.48, weight: .bold)).foregroundStyle(symbol.1)
    }

    private var skin: Color {
        switch skinTone {
        case 1: Color(hex: 0xF5D3B5)
        case 2: Color(hex: 0xE2B48D)
        case 3: Color(hex: 0xC08A5B)
        case 4: Color(hex: 0x8E5B36)
        case 5: Color(hex: 0x5A3A24)
        default: Color(hex: 0xE8B923)
        }
    }
}

/// A town sign for a Fly destination: its initial on a small plate.
struct TownMark: View {
    let title: String
    var size: CGFloat = 18

    var body: some View {
        Text(String(title.prefix(1)).uppercased())
            .font(.poke(size * 0.6)).foregroundStyle(PokeUI.text).pokeTextShadow()
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: 3).fill(PokeUI.cell))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.5), lineWidth: 1))
    }
}

/// An app's Finder icon.
struct AppIcon: View {
    let path: String
    var size: CGFloat = 20

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable().interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityLabel(AppPocket.appName(path))
    }
}

/// A file's preview (images) or its Finder icon.
struct FileThumbnail: View {
    let url: URL
    var size: CGFloat = 32
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.3), lineWidth: 1))
        .task(id: url) {
            let ext = url.pathExtension.lowercased()
            guard ["png", "jpg", "jpeg", "heic", "tiff", "gif"].contains(ext) else { return }
            let target = url
            let side = size * 2
            let data = await Task.detached(priority: .utility) { () -> Data? in
                guard let img = NSImage(contentsOf: target) else { return nil }
                return img.pngThumbnail(maxSide: side)
            }.value
            if let data { image = NSImage(data: data) }
        }
    }
}
