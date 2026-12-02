//
//  PokeGearNotchPlayer.swift
//  PokeNotch
//
//  The expanded notch's music player as the PokéGear Radio (same look as the
//  dock's Radio): album cover on the left, the station, song, tuning dial
//  and game keys in the middle (below the camera), the partner dancing with a
//  game volume bar on the right, and the party dancing along the bottom.
//  Fits the existing expanded-music envelope (no size changes).
//

import SwiftUI

struct PokeGearNotchPlayer: View {
    let track: NowPlayingService.Track
    @ObservedObject var volume: VolumeService
    @EnvironmentObject private var nowPlaying: NowPlayingService
    @EnvironmentObject private var game: GameStore
    @EnvironmentObject private var settings: NotchSettings

    /// Text in the middle stays below the camera housing: 6 pt under the real
    /// notch (32 pt at "Default" scaling, ~38 with "More Space").
    static func cameraClearance(notchHeight: CGFloat) -> CGFloat { max(38, notchHeight + 6) }

    var body: some View {
        let playing = track.isPlaying
        let partner = game.activePokemon()
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 10) {
                // Left: the album cover (clear of the camera, so it can sit high).
                VStack(spacing: 5) {
                    RadioArtwork(image: track.artwork, size: 92, spinning: playing)
                        .padding(3)
                        .poketchCard(fill: PokeUI.ink, radius: 5)
                    PokeEqualizer(playing: playing, columns: 7, segments: 4, cell: 3.5)
                }
                .padding(.top, 8)
                .frame(width: 100)

                center(playing: playing)
                    .padding(.top, Self.cameraClearance(notchHeight: CGFloat(settings.collapsedHeight)))

                // Right: the partner dancing, and the volume.
                VStack(spacing: 6) {
                    PartnerSprite(path: partner?.spriteLocalPath, size: 50, activity: playing ? .dancing : .idle,
                                  bounceTick: game.keyTick, reaction: game.partnerReaction,
                                  balloonSize: 16, balloonLift: 0.3)
                        .background(alignment: .bottom) {
                            BattlePlatform(color: partner?.typeColor ?? PokeUI.blue, width: 56).offset(y: 5)
                        }
                        .frame(height: 62, alignment: .bottom)
                    PokeVolumeBar(volume: volume)
                }
                .padding(.top, 8)
                .frame(width: 104)
            }
            TeamDanceFloorView(
                dancers: game.dancers().filter { !$0.isActive },
                isPlaying: playing,
                grooveBonus: game.grooveBonus(),
                beat: game.keyTick
            )
            .frame(height: 34)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func center(playing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text("POKéGEAR").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                Text(RadioRules.channel(on: Date())).font(.poke(7.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                Spacer(minLength: 2)
                Text(RadioRules.frequencyLabel(RadioRules.frequency(for: track.title)))
                    .font(.poke(11)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            }
            .padding(.bottom, 1)
            .overlay(alignment: .bottom) { Rectangle().fill(PokeUI.red).frame(height: 1.5).offset(y: 2) }
            Text(track.title).font(.poke(13)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
            Text([track.artist, track.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.poke(9)).foregroundStyle(PokeUI.dim).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                VStack(spacing: 2) {
                    RadioTuner(needle: track.progress(at: context.date), height: 20) { f in
                        guard track.duration > 0 else { return }
                        nowPlaying.seek(to: f * track.duration)
                    }
                    HStack {
                        Text(ClockFormat.duration(track.elapsed(at: context.date)))
                        Spacer()
                        Text(ClockFormat.duration(track.duration))
                    }
                    .font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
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
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The system volume as a game bar: VOL tag, drag the bar, click the speaker to mute.
struct PokeVolumeBar: View {
    @ObservedObject var volume: VolumeService

    var body: some View {
        let level = volume.isMuted ? 0 : Double(volume.volume)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text("VOL").font(.poke(7.5)).foregroundStyle(PokeUI.ink)
                    .padding(.horizontal, 3).frame(height: 11)
                    .background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                Spacer(minLength: 0)
                Text(volume.isMuted ? "MUTE" : "\(Int((level * 100).rounded()))")
                    .font(.poke(8.5)).foregroundStyle(volume.isMuted ? PokeUI.red : PokeUI.text)
                Button { volume.toggleMute() } label: {
                    Image(systemName: volume.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 7, weight: .bold))
                }
                .buttonStyle(RadioKeyStyle(width: 16, height: 12))
                .accessibilityLabel(volume.isMuted ? "Unmute" : "Mute")
            }
            GeometryReader { geo in
                GameBar(fraction: level, colors: [PokeUI.green], height: 6)
                    .frame(height: geo.size.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        let f = min(1, max(0, v.location.x / max(1, geo.size.width)))
                        volume.setVolume(Float(f))
                        if volume.isMuted && f > 0 { volume.setMuted(false) }
                    })
            }
            .frame(height: 12)
        }
        .disabled(!volume.isAvailable)
        .opacity(volume.isAvailable ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Volume")
    }
}
