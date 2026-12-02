//
//  NotchCard.swift
//  PokeNotch
//
//  What the open notch shows, and how big it is. The drawing (FloatingNotchView) and
//  the mouse area (WindowManager) both ask here. They used to keep a list each: with
//  a meeting and a battle at once, the notch drew the battle while the mouse area was
//  the (smaller) meeting card, so reaching for Fight closed the notch.
//

import CoreGraphics

enum NotchCard: String, CaseIterable {
    case challenge = "expanded-challenge"
    case evolution = "expanded-evolution"
    case hatch = "expanded-hatch"
    case encounter = "expanded-encounter"
    case eventDetail = "expanded-event-detail"
    case music = "expanded-music"
    case home = "expanded-bare"

    /// The first one that applies wins. A trainer battle keeps the notch until it
    /// ends, and everything in the game comes before meetings and music.
    static func showing(fighting: Bool, challenge: Bool, evolution: Bool, hatch: Bool, encounter: Bool,
                        eventDetail: Bool, music: Bool) -> NotchCard {
        if fighting { return .challenge }
        if evolution { return .evolution }
        if hatch { return .hatch }
        if challenge { return .challenge }
        if encounter { return .encounter }
        if eventDetail { return .eventDetail }
        return music ? .music : .home
    }

    /// A game moment waiting for you (not a meeting, music or the home).
    var isGameMoment: Bool {
        switch self {
        case .challenge, .evolution, .hatch, .encounter: true
        case .eventDetail, .music, .home: false
        }
    }

    /// The card's size without the ears (the inverted top corners).
    func size(expandedWidth: CGFloat, expandedHeight: CGFloat) -> CGSize {
        let width = max(expandedWidth, CalendarNotchMetrics.expandedSize.width)
        switch self {
        case .challenge, .home:
            return CGSize(width: width, height: max(expandedHeight, CalendarNotchMetrics.expandedSize.height,
                                                    FloatingNotchView.pokemonExpandedHeight))
        case .evolution, .hatch, .encounter:
            // A compact card right under the hardware notch, where the companion sits.
            return CGSize(width: width, height: FloatingNotchView.pokemonEventHeight)
        case .eventDetail:
            return CGSize(width: EventDetailMetrics.eventOnlySize.width + FloatingNotchView.featureCompanionWidth,
                          height: EventDetailMetrics.eventOnlySize.height)
        case .music:
            return CGSize(width: NowPlayingMetrics.expandedSize.width + FloatingNotchView.musicCompanionWidth
                            + FloatingNotchView.musicVolumeWidth,
                          height: NowPlayingMetrics.expandedSize.height + FloatingNotchView.musicDanceFloorHeight)
        }
    }

    /// Room for the biggest card.
    static func largest(expandedWidth: CGFloat, expandedHeight: CGFloat) -> CGSize {
        allCases.reduce(CGSize.zero) { biggest, card in
            let s = card.size(expandedWidth: expandedWidth, expandedHeight: expandedHeight)
            return CGSize(width: max(biggest.width, s.width), height: max(biggest.height, s.height))
        }
    }
}

extension GameStore {
    /// What the notch shows when open, given the meeting and the music.
    func notchCard(eventDetail: Bool, music: Bool) -> NotchCard {
        NotchCard.showing(fighting: challenge?.phase == .fighting,
                          challenge: challenge != nil,
                          // Like in the games, it waits for the battle to end.
                          evolution: pendingEvolution != nil && battle == nil,
                          hatch: pendingHatch != nil,
                          encounter: currentEncounter != nil,
                          eventDetail: eventDetail,
                          music: music)
    }

    /// Something in the game is waiting, so meetings don't open over it.
    var hasNotchMoment: Bool { notchCard(eventDetail: false, music: false).isGameMoment }
}

extension EventCountdownController {
    /// The meeting's card was asked for, and its meeting still exists.
    var showsDetail: Bool { isDetailPresented && trackedEvent != nil }
}
