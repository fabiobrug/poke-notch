//
//  DockMusicViews.swift
//  PokeNotch
//
//  The PokéGear Radio look shared by the dock's music tile and the Radio panel:
//  the album art in a game frame (a spinning Poké Ball record when there's none), a block equalizer, an FM tuning dial with a red needle and
//  game command keys.
//

import AppKit
import SwiftUI

// MARK: - Album art

/// The album art (smooth, as the player gives it), or a Poké Ball record that
/// spins while music plays when there's no art.
struct RadioArtwork: View {
    let image: NSImage?
    var size: CGFloat
    var spinning = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                PokeRecord(spinning: spinning)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(2, size * 0.05)))
    }
}

/// A vinyl record whose label is a Poké Ball.
struct PokeRecord: View {
    var spinning: Bool

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            LoopingPhase(period: 2.4, curve: .linear, active: spinning) { p in
                ZStack {
                    Circle().fill(Color(hex: 0x15171C))
                    ForEach(0..<3, id: \.self) { i in
                        Circle().strokeBorder(Color.white.opacity(0.07), lineWidth: max(0.5, s * 0.02))
                            .padding(s * (0.1 + Double(i) * 0.08))
                    }
                    PokeBallMark(filled: true, size: s * 0.36)
                    // A glint so the turning shows.
                    Capsule().fill(Color.white.opacity(0.12)).frame(width: s * 0.06, height: s * 0.3).offset(y: -s * 0.3)
                }
                .rotationEffect(.degrees(p * 360))
            }
            .frame(width: s, height: s)
            .background(Color(hex: 0x262A33))
        }
    }
}

// MARK: - Block equalizer

/// The level meter as game blocks: green, then gold, red on top.
struct PokeEqualizer: View {
    let playing: Bool
    var columns = 5
    var segments = 4
    var cell: CGFloat = 3

    var body: some View {
        LoopingPhase(period: 0.95, curve: .linear, active: playing) { p in
            HStack(alignment: .bottom, spacing: max(0.75, cell * 0.3)) {
                ForEach(0..<columns, id: \.self) { c in
                    let wave = abs(sin((p * 2 + Double(c) * 0.29) * .pi * Double(1 + c % 3)))
                    let level = playing ? max(1, Int((wave * Double(segments)).rounded(.up))) : 1
                    VStack(spacing: max(0.75, cell * 0.3)) {
                        ForEach((0..<segments).reversed(), id: \.self) { s in
                            Rectangle()
                                .fill(s < level ? color(s) : PokeUI.ink.opacity(0.55))
                                .frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func color(_ segment: Int) -> Color {
        if segment == segments - 1 { return PokeUI.red }
        if segment >= segments - 2 { return PokeUI.gold }
        return PokeUI.green
    }
}

// MARK: - Tuning dial

/// The PokéGear's tuning dial: tick marks, 88–108 labels and a red needle that
/// travels through the song. Click or drag it to jump.
struct RadioTuner: View {
    /// Song progress, 0…1.
    let needle: Double
    var height: CGFloat = 24
    var labels = true
    var onSeek: ((Double) -> Void)?
    @State private var dragging: Double?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let at = dragging ?? needle
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 3).fill(PokeUI.ink.opacity(0.75))
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(0...40, id: \.self) { i in
                        Rectangle()
                            .fill(PokeUI.frame.opacity(i % 5 == 0 ? 0.75 : 0.3))
                            .frame(width: 1, height: i % 5 == 0 ? height * 0.42 : height * 0.22)
                        if i < 40 { Spacer(minLength: 0) }
                    }
                }
                .padding(.horizontal, 5).padding(.bottom, 3)
                if labels {
                    HStack {
                        ForEach([88, 92, 96, 100, 104, 108], id: \.self) { mhz in
                            Text("\(mhz)").font(.poke(6.5)).foregroundStyle(PokeUI.dim)
                            if mhz < 108 { Spacer(minLength: 0) }
                        }
                    }
                    .padding(.horizontal, 2)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 1)
                }
                Rectangle().fill(PokeUI.red)
                    .frame(width: 2, height: height - 4)
                    .overlay(alignment: .top) { Rectangle().fill(PokeUI.red).frame(width: 6, height: 2) }
                    .offset(x: 5 + (w - 10) * CGFloat(min(1, max(0, at))) - 1, y: -2)
            }
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.45), lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard onSeek != nil else { return }
                    dragging = min(1, max(0, Double((v.location.x - 5) / max(1, w - 10))))
                }
                .onEnded { _ in
                    if let dragging { onSeek?(dragging) }
                    dragging = nil
                })
        }
        .frame(height: height)
        .accessibilityLabel("Tuning dial: song position")
    }
}

// MARK: - Keys

/// A small radio key: a dark framed plate; the main one (play) is red.
struct RadioKeyStyle: ButtonStyle {
    var main = false
    var width: CGFloat = 16
    var height: CGFloat = 13

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(PokeUI.text)
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 2.5)
                .fill(main ? PokeGameColors.fight.opacity(configuration.isPressed ? 1 : 0.85)
                           : (configuration.isPressed ? PokeUI.cell : PokeUI.panelAlt)))
            .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(PokeUI.frame.opacity(main ? 0.9 : 0.45), lineWidth: 0.75))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
    }
}

// MARK: - Dock tile

/// The music tile, drawn at the dock's base tile size (52 tall): PokéGear style.
struct DockMusicTile: View {
    @EnvironmentObject private var nowPlaying: NowPlayingService
    /// Opens the full Radio panel.
    let onOpen: () -> Void

    var body: some View {
        GeometryReader { geo in
            let track = nowPlaying.track
            Group {
                if geo.size.width < 90 {
                    square(track)
                } else {
                    wide(track, width: geo.size.width)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
        }
    }

    private func wide(_ track: NowPlayingService.Track?, width: CGFloat) -> some View {
        let playing = track?.isPlaying ?? false
        return HStack(spacing: 5) {
            RadioArtwork(image: track?.artwork, size: 40, spinning: playing)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(PokeUI.frame.opacity(0.7), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 3) {
                    Text(track.map { RadioRules.frequencyLabel(RadioRules.frequency(for: $0.title)) } ?? "FM --.-")
                        .font(.poke(6.5)).foregroundStyle(PokeUI.gold)
                    Spacer(minLength: 0)
                    PokeEqualizer(playing: playing, columns: 4, segments: 3, cell: 2.2)
                }
                Text(track?.title ?? "Only static…")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
                Text(track.map { $0.artist.isEmpty ? ($0.album ?? "") : $0.artist } ?? "Press play to tune in")
                    .font(.poke(6.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                HStack(spacing: 3) {
                    if let track, track.duration > 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            GameBar(fraction: track.progress(at: context.date), colors: [PokeUI.blue], height: 2.5)
                        }
                    } else {
                        GameBar(fraction: 0, colors: [PokeUI.blue], height: 2.5)
                    }
                    if width > 130 { keys(track) }
                }
            }
            if width <= 130 {
                Button { nowPlaying.togglePlayPause() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 7, weight: .heavy))
                }
                .buttonStyle(RadioKeyStyle(main: true, width: 18, height: 16))
                .accessibilityLabel(playing ? "Pause" : "Play")
            }
        }
        .padding(.horizontal, 6)
    }

    private func keys(_ track: NowPlayingService.Track?) -> some View {
        let playing = track?.isPlaying ?? false
        return HStack(spacing: 2) {
            Button { nowPlaying.previousTrack() } label: { Image(systemName: "backward.fill").font(.system(size: 5.5, weight: .heavy)) }
                .buttonStyle(RadioKeyStyle(width: 13, height: 11))
                .accessibilityLabel("Previous track")
            Button { nowPlaying.togglePlayPause() } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 6, weight: .heavy))
            }
            .buttonStyle(RadioKeyStyle(main: true, width: 15, height: 11))
            .accessibilityLabel(playing ? "Pause" : "Play")
            Button { nowPlaying.nextTrack() } label: { Image(systemName: "forward.fill").font(.system(size: 5.5, weight: .heavy)) }
                .buttonStyle(RadioKeyStyle(width: 13, height: 11))
                .accessibilityLabel("Next track")
        }
    }

    private func square(_ track: NowPlayingService.Track?) -> some View {
        let playing = track?.isPlaying ?? false
        return ZStack(alignment: .bottomTrailing) {
            RadioArtwork(image: track?.artwork, size: 40, spinning: playing)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(PokeUI.frame.opacity(0.7), lineWidth: 1))
            Button { nowPlaying.togglePlayPause() } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 6.5, weight: .heavy))
            }
            .buttonStyle(RadioKeyStyle(main: true, width: 16, height: 13))
            .offset(x: 3, y: 3)
            .accessibilityLabel(playing ? "Pause" : "Play")
        }
    }
}
