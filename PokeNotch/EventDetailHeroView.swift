//
//  EventDetailHeroView.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//
//  Featured calendar event in the expanded notch, in the game UI: the partner
//  stands at the left, the meeting and its command buttons on the right.
//

import AppKit
import SwiftUI

enum EventDetailMetrics {
    /// Card body without the partner slot (the notch adds `featureCompanionWidth`).
    nonisolated static let eventOnlySize = CGSize(width: 360, height: 190)
    /// Left column where the partner stands. It runs the full card height: the
    /// camera housing only covers the middle of the top edge.
    nonisolated static let partnerColumnWidth: CGFloat = 100
    /// Text starts below the camera housing (hardware notch is ~32pt tall).
    nonisolated static let textTopInset: CGFloat = 40
}

/// Expanded calendar card: the partner on its battle platform at the left, the
/// meeting on the right in the game UI (status label, HP-style time bar, command
/// buttons). Nothing sits in the top band the camera housing hides.
struct FocusedEventDetailView: View {
    let event: CalendarService.Event
    var partnerPath: String? = nil
    var partnerTypes: [String] = []
    /// Optional: skip (permanently hide) this event from the countdown.
    var onSkip: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            PokemonStage(path: partnerPath, types: partnerTypes, size: 68, flipped: true)
                .frame(width: EventDetailMetrics.partnerColumnWidth)
                .padding(.bottom, 20)
                .allowsHitTesting(false)
            EventDetailHeroView(event: event, onSkip: onSkip)
                .padding(.top, EventDetailMetrics.textTopInset)
                .padding(.trailing, 20)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

struct EventDetailHeroView: View {
    let event: CalendarService.Event
    var onSkip: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                header(at: ctx.date)
            }

            Spacer(minLength: 8)

            actionRow
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func header(at now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                SectionLabel(text: statusText(at: now),
                             icon: event.isAllDay ? "calendar" : "calendar.badge.clock",
                             color: accent)
                Spacer(minLength: 0)
                if event.isAllDay {
                    GameChip(text: "ALL DAY")
                }
            }

            Text(event.title)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

            HStack(spacing: 6) {
                Text(timeRangeText)
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.75))
                    .layoutPriority(1)
                Circle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 3, height: 3)
                Text(event.calendarTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.top, 3)

            if let remaining = remainingFraction(at: now) {
                // The meeting's time left, drained like a Pokémon's HP.
                HStack(spacing: 6) {
                    Text("TIME")
                        .font(.system(size: 8, weight: .black))
                        .tracking(0.6)
                        .foregroundStyle(Color(hex: 0xFACC15))
                    HPBar(fraction: remaining, height: 5)
                }
                .padding(.top, 8)
            }
        }
    }

    private var accent: Color {
        Color(red: event.accent.red, green: event.accent.green, blue: event.accent.blue)
    }

    private func statusText(at now: Date) -> String {
        if event.isAllDay {
            return "Today"
        }
        if event.startDate <= now && now < event.endDate {
            let s = event.endDate.timeIntervalSince(now)
            return "Ends in \(EventCountdownChipView.format(seconds: s, prefix: ""))"
        }
        if event.startDate > now {
            let s = event.startDate.timeIntervalSince(now)
            if s <= 60 { return "Starting now" }
            return "Starts in \(EventCountdownChipView.format(seconds: s, prefix: ""))"
        }
        return "Ended"
    }

    /// Fraction of the meeting still left while it's running; nil otherwise.
    private func remainingFraction(at now: Date) -> Double? {
        guard !event.isAllDay, event.startDate <= now, now < event.endDate else { return nil }
        let total = event.endDate.timeIntervalSince(event.startDate)
        guard total > 0 else { return nil }
        return event.endDate.timeIntervalSince(now) / total
    }

    private var timeRangeText: String {
        if event.isAllDay { return "All-day" }
        let start = event.startDate.formatted(.dateTime.hour().minute())
        let end = event.endDate.formatted(.dateTime.hour().minute())
        return "\(start) – \(end)"
    }

    @ViewBuilder
    private var actionRow: some View {
        let location = event.location
        let mapsURL = event.mapsURL
        let meetingURL = event.meetingURL

        HStack(spacing: 12) {
            if let meetingURL {
                Button {
                    NSWorkspace.shared.open(meetingURL)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "video.fill").font(.system(size: 10, weight: .bold))
                        Text("Join")
                    }
                }
                .buttonStyle(.game(PokeGameColors.pokemon))
                .fixedSize()
            }
            if let location, !location.isEmpty {
                Button {
                    if let mapsURL { NSWorkspace.shared.open(mapsURL) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin").font(.system(size: 9, weight: .bold))
                        Text(location).truncationMode(.tail)
                    }
                    .frame(maxWidth: 104)
                }
                .buttonStyle(.gameSecondary(accent, compact: true))
                .disabled(mapsURL == nil)
                .help(location)
            }
            Spacer(minLength: 0)
            if let onSkip {
                Button(action: onSkip) {
                    HStack(spacing: 4) {
                        Image(systemName: "forward.end.fill").font(.system(size: 8, weight: .bold))
                        Text("Skip")
                    }
                }
                .buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                .fixedSize()
                .help("Hide this event from the notch countdown")
            }
        }
    }
}

#if DEBUG
#Preview("Event Detail") {
    FocusedEventDetailView(event: PreviewSamples.event)
        .notchPreviewSurface(
            width: EventDetailMetrics.eventOnlySize.width,
            height: EventDetailMetrics.eventOnlySize.height
        )
}
#endif

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
