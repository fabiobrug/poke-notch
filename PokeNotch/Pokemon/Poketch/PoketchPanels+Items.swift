//
//  PoketchPanels+Items.swift
//  PokeNotch
//
//  Item-ish apps: Dowsing (folder watch), Item Storage (shelf), Link Trade
//  (AirDrop), Snap (screenshots), Copycat (clipboard), Sketch (color picker),
//  Emotes (emoji), Fresh Water and the Converter.
//

import SwiftUI

// MARK: - Dowsing

struct DowsingApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: hub.dowsingNew > 0 ? "\(hub.dowsingNew) NEW!" : "DOWSING") {
            if !hub.state.dowsingEnabled {
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Dowsing Machine")
                    Text("It reacts to new files: the latest items in Downloads (or a folder you pick) and how many arrived since you last looked.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("Dowse Downloads") { hub.enableDowsing() }
                            .buttonStyle(.game(PokeGameColors.bag, compact: true))
                        Button("Pick a folder") { hub.chooseDowsingFolder() }
                            .buttonStyle(.gameSecondary(compact: true))
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        SectionLabel(text: hub.dowsingFolderURL.lastPathComponent)
                        Spacer()
                        Button("Open") { NSWorkspace.shared.open(hub.dowsingFolderURL) }.buttonStyle(PokeMiniButtonStyle())
                        Button("Folder") { hub.chooseDowsingFolder() }.buttonStyle(PokeMiniButtonStyle())
                    }
                    if hub.dowsingFiles.isEmpty {
                        Text("Nothing here… the machine is quiet.").font(.poke(10)).foregroundStyle(PokeUI.dim)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(hub.dowsingFiles) { file in
                                FileRow(file: file, isNew: hub.state.dowsingSeenAt.map { file.modified > $0 } ?? false)
                            }
                        }
                    }
                }
            }
        }
        .onDisappear { hub.markDowsingSeen() }
    }
}

/// A file line: icon, name, age; click opens, drag carries the file out.
private struct FileRow: View {
    let file: PoketchFile
    var isNew = false
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Button { NSWorkspace.shared.open(file.url) } label: {
                HStack(spacing: 6) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path)).resizable().frame(width: 16, height: 16)
                    Text(file.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    if isNew {
                        Text("NEW").font(.poke(7)).foregroundStyle(PokeUI.ink)
                            .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                    }
                    Text(file.modified.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                        .font(.poke(7.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
            }
            .buttonStyle(PokeMenuItemStyle(size: 9.5))
            .onDrag { NSItemProvider(contentsOf: file.url) ?? NSItemProvider() }
            if let onRemove {
                Button(action: onRemove) { Image(systemName: "xmark").font(.system(size: 7, weight: .bold)) }
                    .buttonStyle(PokeMiniButtonStyle())
                    .accessibilityLabel("Take \(file.name) out")
            }
        }
    }
}

// MARK: - Item Storage (shelf)

struct ItemStorageApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: "\(hub.state.storage.count) STORED") {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SectionLabel(text: "Item Storage")
                    Spacer()
                    Button("Store files") { hub.addToStorage(hub.pickFiles(prompt: "Store")) }.buttonStyle(PokeMiniButtonStyle())
                    if !hub.state.storage.isEmpty {
                        Button("Empty") { hub.mutate { $0.storage = [] } }.buttonStyle(PokeMiniButtonStyle())
                    }
                }
                if hub.state.storage.isEmpty {
                    Text("Mid-drag, drop files on the notch's ITEM STORAGE side to keep them here. Drag them out when you need them.")
                        .font(.poke(9.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(hub.state.storage.reversed(), id: \.self) { path in
                                let url = URL(fileURLWithPath: path)
                                FileRow(file: PoketchFile(url: url, modified: (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date(), size: 0),
                                        onRemove: { hub.removeFromStorage(path) })
                            }
                        }
                    }
                }
            }
        }
        .onAppear { hub.pruneStorage() }
    }
}

// MARK: - Link Trade (AirDrop)

struct LinkTradeApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: "LINK TRADE") {
            HStack(spacing: 14) {
                LoopingPhase(period: 1.8, curve: .linear) { p in
                    ZStack {
                        ForEach(0..<2, id: \.self) { i in
                            let t = (p + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
                            Circle().strokeBorder(PokeUI.blue.opacity(0.6 * (1 - t)), lineWidth: 1.5)
                                .frame(width: 30 + 50 * t, height: 30 + 50 * t)
                        }
                        Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 22, weight: .bold))
                            .foregroundStyle(PokeUI.text)
                    }
                }
                .frame(width: 90, height: 90)
                .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Trade over AirDrop")
                    Text("Drag files to the notch and drop them on the LINK TRADE side, or pick them here.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("Choose files") { hub.trade(hub.pickFiles(prompt: "Trade")) }
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                        if !hub.state.storage.isEmpty {
                            Button("Trade stored items") {
                                hub.trade(hub.state.storage.map { URL(fileURLWithPath: $0) })
                            }
                            .buttonStyle(.gameSecondary(compact: true))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Snap (screenshots)

struct SnapApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: "SNAP ALBUM") {
            if !hub.state.snapEnabled {
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Snap")
                    Text("Your latest screenshots, ready to drag straight into a chat, a doc or an email.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Show my screenshots") { hub.enableSnap() }
                        .buttonStyle(.game(PokeGameColors.fight, compact: true))
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        SectionLabel(text: FolderScanner.screenshotsFolder.lastPathComponent)
                        Spacer()
                        Button("Open folder") { NSWorkspace.shared.open(FolderScanner.screenshotsFolder) }
                            .buttonStyle(PokeMiniButtonStyle())
                    }
                    if hub.snaps.isEmpty {
                        Text("No screenshots yet. Press Shift-Command-4 and snap something!")
                            .font(.poke(10)).foregroundStyle(PokeUI.dim)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ForEach(hub.snaps.prefix(10)) { snap in
                            Button { NSWorkspace.shared.open(snap.url) } label: {
                                FileThumbnail(url: snap.url, size: 52)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .onDrag { NSItemProvider(contentsOf: snap.url) ?? NSItemProvider() }
                            .help(snap.name)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Copycat (clipboard)

struct CopycatApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: hub.state.copycatEnabled ? "COPYING" : "RESTING") {
            if !hub.state.copycatEnabled {
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Copycat")
                    Text("Copycat remembers what you copy (text, images, files) so you can copy it again later and pin the keepers. Passwords from password managers are skipped.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Start Copycat") { hub.setCopycat(true) }
                        .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SectionLabel(text: "\(hub.clips.count) copied")
                        Spacer()
                        Button("Clear") { hub.clearClips() }.buttonStyle(PokeMiniButtonStyle())
                        Button("Stop") { hub.setCopycat(false) }.buttonStyle(PokeMiniButtonStyle())
                    }
                    if hub.clips.isEmpty {
                        Text("Copy something and it shows up here.").font(.poke(10)).foregroundStyle(PokeUI.dim)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(hub.clips) { clip in
                                ClipRow(clip: clip, onCopy: { hub.copyBack(clip) },
                                        onPin: { hub.togglePin(clip) }, onRemove: { hub.removeClip(clip) })
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ClipRow: View {
    let clip: ClipItem
    let onCopy: () -> Void
    let onPin: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onCopy) {
                HStack(spacing: 6) {
                    if clip.kind == .image, let data = clip.image, let image = NSImage(data: data) {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                            .frame(width: 26, height: 16).clipShape(RoundedRectangle(cornerRadius: 2))
                    } else {
                        Text(clip.kind == .file ? "FILE" : "TEXT").font(.poke(7)).foregroundStyle(PokeUI.dim).frame(width: 26)
                    }
                    Text(clip.preview).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(clip.copiedAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                        .font(.poke(7.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
            }
            .buttonStyle(PokeMenuItemStyle(size: 9.5))
            Button(action: onPin) { Text(clip.pinned ? "PINNED" : "PIN").font(.poke(7.5)) }
                .buttonStyle(PokeMiniButtonStyle())
                .disabled(clip.kind == .image && !clip.pinned)
            Button(action: onRemove) { Image(systemName: "xmark").font(.system(size: 7, weight: .bold)) }
                .buttonStyle(PokeMiniButtonStyle())
                .accessibilityLabel("Forget this copy")
        }
    }
}

// MARK: - Sketch (color picker)

struct SketchApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        PoketchSplit(caption: "SKETCH") {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Sketch a color")
                    Text("Point at anything on screen and click. Its code is copied right away.")
                        .font(.poke(10)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Sketch!") { hub.sampleColor() }
                        .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    if let last = hub.state.colors.first {
                        HStack(spacing: 8) {
                            swatch(last, size: 30)
                            Text(last).font(.poke(16)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel(text: "Recent")
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 5), count: 6), spacing: 5) {
                        ForEach(hub.state.colors, id: \.self) { hex in
                            Button { hub.copyColor(hex) } label: { swatch(hex, size: 22) }
                                .buttonStyle(.plain)
                                .help(hex)
                        }
                    }
                    if hub.state.colors.isEmpty {
                        Text("No colors yet.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: 160)
            }
        }
    }

    private func swatch(_ hex: String, size: CGFloat) -> some View {
        let c = ColorHex.components(hex) ?? (0, 0, 0)
        return RoundedRectangle(cornerRadius: 3).fill(Color(red: c.r, green: c.g, blue: c.b))
            .frame(width: size, height: size)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Emotes (emoji)

struct EmotesApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                SectionLabel(text: "Emotes")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 10), spacing: 6) {
                    ForEach(Emote.ranked(uses: hub.state.emoteUses), id: \.self) { emote in
                        Button { hub.copyEmote(emote) } label: {
                            EmoteBubble(emote: emote, size: 30, skinTone: hub.state.skinTone)
                        }
                        .buttonStyle(.plain)
                        .help("Copy \(emote.name.lowercased())")
                    }
                }
                Text("One click copies the emoji. Most used come first.")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .poketchCard()
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Skin tone")
                HStack(spacing: 4) {
                    ForEach(0..<6, id: \.self) { tone in
                        Button { hub.mutate { $0.skinTone = tone } } label: {
                            EmoteBubble(emote: .wave, size: 16, skinTone: tone)
                                .overlay(RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(hub.state.skinTone == tone ? PokeUI.red : .clear, lineWidth: 2)
                                    .padding(-2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Skin tone \(tone)")
                    }
                }
                Button("All emoji") { hub.openCharacterViewer() }.buttonStyle(PokeMiniButtonStyle())
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(width: 128)
            .frame(maxHeight: .infinity, alignment: .top)
            .gamePanel(tint: PokeUI.gold)
        }
    }
}

// MARK: - Fresh Water

struct FreshWaterApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let now = Date()
        let today = WaterRules.today(hub.state.water, now: now)
        let goal = max(1, hub.state.waterGoal)
        let week = WaterRules.week(hub.state.water, now: now)
        PoketchSplit(caption: today >= goal ? "REFRESHED!" : "THIRSTY") {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(today)").font(.poke(30)).foregroundStyle(today >= goal ? PokeUI.green : PokeUI.text).pokeTextShadow()
                        Text("/ \(goal) glasses today").font(.poke(10)).foregroundStyle(PokeUI.dim)
                    }
                    HStack(spacing: 3) {
                        ForEach(0..<min(goal, 12), id: \.self) { i in
                            Image(systemName: i < today ? "drop.fill" : "drop")
                                .font(.system(size: 12))
                                .foregroundStyle(i < today ? PokeUI.blue : PokeUI.dim)
                        }
                    }
                    HStack(spacing: 8) {
                        Button("Drink a glass") { hub.drink(1) }
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                        Button("Undo") { hub.drink(-1) }
                            .buttonStyle(.gameSecondary(compact: true))
                            .disabled(today == 0)
                    }
                    HStack(spacing: 6) {
                        Text("DAILY GOAL").font(.poke(8)).foregroundStyle(PokeUI.dim)
                        PoketchCycler(values: Array(4...14), selection: Binding(
                            get: { hub.state.waterGoal },
                            set: { v in hub.mutate { $0.waterGoal = v } }
                        ), label: { "\($0)" }, width: 60)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SectionLabel(text: "This week")
                        Spacer()
                        Text("\(week.reduce(0, +))").font(.poke(10)).foregroundStyle(PokeUI.gold)
                    }
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(Array(week.enumerated()), id: \.offset) { i, glasses in
                            VStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(glasses >= goal ? PokeUI.green : PokeUI.blue)
                                    .frame(width: 12, height: max(2, 60 * min(1.2, Double(glasses) / Double(goal))))
                                Text(dayLetter(back: 6 - i, now: now)).font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                            }
                        }
                    }
                    .frame(height: 82, alignment: .bottom)
                }
                .frame(width: 140)
            }
        }
    }

    private func dayLetter(back: Int, now: Date) -> String {
        let day = Calendar.current.date(byAdding: .day, value: -back, to: now) ?? now
        return String(day.formatted(.dateTime.weekday(.narrow)))
    }
}

// MARK: - Converter

struct ConverterApp: View {
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let s = hub.state
        let value = Double(s.converterValue.replacingOccurrences(of: ",", with: ".")) ?? 0
        let result = UnitConversion.convert(value, from: s.converterFrom, to: s.converterTo)
        PoketchSplit(caption: s.converterKind.title) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(ConverterKind.allCases, id: \.self) { kind in
                        Button(kind.title) { setKind(kind) }
                            .buttonStyle(PokeMenuItemStyle(size: 10, color: kind == s.converterKind ? PokeUI.gold : PokeUI.text))
                            .fixedSize()
                    }
                }
                HStack(spacing: 8) {
                    PoketchField(prompt: "1", text: Binding(
                        get: { hub.state.converterValue },
                        set: { v in hub.mutate { $0.converterValue = v } }
                    ))
                    .frame(width: 90)
                    PoketchCycler(values: s.converterKind.units, selection: Binding(
                        get: { hub.state.converterFrom },
                        set: { u in hub.mutate { $0.converterFrom = u } }
                    ), label: { $0.symbol }, width: 70)
                    Button {
                        hub.mutate { st in swap(&st.converterFrom, &st.converterTo) }
                    } label: { Image(systemName: "arrow.left.arrow.right").font(.system(size: 9, weight: .bold)) }
                    .buttonStyle(PokeMiniButtonStyle())
                    .accessibilityLabel("Swap units")
                    PoketchCycler(values: s.converterKind.units, selection: Binding(
                        get: { hub.state.converterTo },
                        set: { u in hub.mutate { $0.converterTo = u } }
                    ), label: { $0.symbol }, width: 70)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(result.map(UnitConversion.format) ?? "—").font(.poke(26)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(s.converterTo.symbol).font(.poke(12)).foregroundStyle(PokeUI.dim)
                }
                if let line = pokedexLine(value: value, unit: s.converterFrom) {
                    Text(line).font(.poke(9)).foregroundStyle(PokeUI.gold)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func setKind(_ kind: ConverterKind) {
        let units = kind.units
        hub.mutate {
            $0.converterKind = kind
            $0.converterFrom = units.first ?? $0.converterFrom
            $0.converterTo = units.dropFirst().first ?? $0.converterTo
        }
    }

    /// A Pokédex aside: lengths and weights in Pikachu (0.4 m, 6.0 kg).
    private func pokedexLine(value: Double, unit: ConverterUnit) -> String? {
        switch unit.kind {
        case .length:
            guard let meters = UnitConversion.convert(value, from: unit, to: .meter), meters >= 0.2 else { return nil }
            return "That's about \(UnitConversion.format(meters / 0.4)) Pikachu tall."
        case .weight:
            guard let kg = UnitConversion.convert(value, from: unit, to: .kilogram), kg >= 3 else { return nil }
            return "That weighs about \(UnitConversion.format(kg / 6.0)) Pikachu."
        default:
            return nil
        }
    }
}
