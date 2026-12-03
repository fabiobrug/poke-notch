//
//  DockMotion.swift
//  PokeNotch
//
//  The bar following the pointer. DockBarPlan is the bar at rest and works out where
//  everything goes for a pointer position; DockMotion hands that to the few views that
//  move, so the rest of the bar is never drawn again for it.
//

import Combine
import CoreGraphics

/// The bar at rest.
nonisolated struct DockBarPlan: Equatable, Sendable {
    /// Icons magnify; tiles and separators don't. Separators have no name either.
    enum Kind: Sendable { case icon, tile, separator }

    struct Slot: Equatable, Sendable {
        let id: String
        let width: Double
        let kind: Kind
    }

    /// Where everything goes for one pointer position.
    struct Pose: Equatable, Sendable {
        var scales: [Double]
        /// Center of each slot, in the window.
        var centers: [Double]
        /// The whole bar's width.
        var width: Double
        /// The slot under the pointer.
        var hovered: Int?
    }

    let slots: [Slot]
    let icon: Double
    let hover: DockHover
    let spacing: Double
    /// Room at each end of the bar.
    let padding: Double
    /// The window's.
    let size: CGSize
    let barHeight: Double
    /// Where the slots' centers are at rest.
    let centers: [Double]

    init(slots: [Slot], icon: Double, hover: DockHover, spacing: Double, padding: Double, size: CGSize, barHeight: Double) {
        self.slots = slots
        self.icon = icon
        self.hover = hover
        self.spacing = spacing
        self.padding = padding
        self.size = size
        self.barHeight = barHeight
        let total = Self.width(slots.map(\.width), spacing: spacing)
        centers = DockLayout.centers(widths: slots.map(\.width), spacing: spacing, leading: (Double(size.width) - total) / 2)
    }

    private static func width(_ widths: [Double], spacing: Double) -> Double {
        widths.reduce(0, +) + spacing * Double(max(0, widths.count - 1))
    }

    var restWidth: Double { Self.width(slots.map(\.width), spacing: spacing) + padding * 2 }

    func pose(hoverX: Double?) -> Pose {
        guard let x = hoverX else {
            return Pose(scales: slots.map { _ in 1 }, centers: centers, width: restWidth, hovered: nil)
        }
        let hovered = hoveredIndex(x)
        let scales: [Double] = slots.indices.map { i in
            guard slots[i].kind == .icon else { return 1 }
            switch hover {
            case .magnify: return DockLayout.magnification(distance: x - centers[i], icon: icon)
            case .scale: return i == hovered ? DockLayout.hoverScale : 1
            case .none: return 1
            }
        }
        // Magnified icons push the others aside; a scaled one just grows.
        let widths = hover == .magnify ? zip(slots, scales).map { $0.width * $1 } : slots.map(\.width)
        let total = Self.width(widths, spacing: spacing)
        return Pose(scales: scales,
                    centers: DockLayout.centers(widths: widths, spacing: spacing, leading: (Double(size.width) - total) / 2),
                    width: total + padding * 2, hovered: hovered)
    }

    private func hoveredIndex(_ x: Double) -> Int? {
        guard let i = slots.indices.min(by: { abs(centers[$0] - x) < abs(centers[$1] - x) }),
              abs(centers[i] - x) <= slots[i].width / 2 + spacing, slots[i].kind != .separator else { return nil }
        return i
    }
}

extension DockHover {
    /// How big an icon gets.
    nonisolated var maxScale: Double {
        switch self {
        case .magnify: DockLayout.maxMagnification
        case .scale: DockLayout.hoverScale
        case .none: 1
        }
    }
}

/// A number one view follows.
@MainActor
final class DockValue: ObservableObject {
    @Published private(set) var value: CGFloat

    init(_ value: CGFloat) { self.value = value }

    fileprivate func set(_ new: CGFloat) {
        if value != new { value = new }
    }
}

/// One slot's move. Each part is followed on its own, so only what changed is updated.
@MainActor
final class DockSlotMotion {
    let scale = DockValue(1)
    /// How far it's pushed aside.
    let shift = DockValue(0)
    let look = DockSlotLook()
}

/// What changes in a slot's drawing (not on each move of the pointer).
@MainActor
final class DockSlotLook: ObservableObject {
    @Published fileprivate(set) var isZoomed = false
    /// Only tiles light up: an icon under the pointer is just bigger.
    @Published fileprivate(set) var isHovered = false
}

/// The name tag: which slot it's over, its x from the middle of the window, and how
/// high that slot reaches.
@MainActor
final class DockTagMotion {
    /// The slot's id (the tag is drawn again only when this changes).
    @MainActor
    final class Name: ObservableObject {
        @Published fileprivate(set) var id: String?
    }

    let name = Name()
    let x = DockValue(0)
    let top = DockValue(0)
}

/// Moves the bar's views to a pose, touching only the ones that changed.
@MainActor
final class DockMotion {
    /// How much wider the bar is than at rest.
    let extraWidth = DockValue(0)
    let tag = DockTagMotion()
    private var slots: [String: DockSlotMotion] = [:]

    /// Moves smaller than this (points) aren't seen, and most are: the far end of the bar
    /// only trembles while the pointer crosses the icons.
    nonisolated static let step: Double = 0.25

    nonisolated static func rounded(_ value: Double, step: Double = step) -> CGFloat {
        CGFloat((value / step).rounded() * step)
    }

    func slot(_ id: String) -> DockSlotMotion {
        if let motion = slots[id] { return motion }
        let motion = DockSlotMotion()
        slots[id] = motion
        return motion
    }

    func show(_ pose: DockBarPlan.Pose, of plan: DockBarPlan) {
        for (i, slot) in plan.slots.enumerated() {
            let motion = self.slot(slot.id)
            let scale = 1 + Self.rounded(pose.scales[i] - 1, step: Self.step / max(1, plan.icon))
            motion.scale.set(scale)
            motion.shift.set(Self.rounded(pose.centers[i] - plan.centers[i]))
            let look = motion.look, lit = slot.kind == .tile && i == pose.hovered
            if look.isZoomed != (scale > 1) { look.isZoomed = scale > 1 }
            if look.isHovered != lit { look.isHovered = lit }
        }
        extraWidth.set(Self.rounded(pose.width - plan.restWidth, step: Self.step * 2))
        if let i = pose.hovered {
            tag.x.set(Self.rounded(pose.centers[i] - Double(plan.size.width) / 2))
            tag.top.set(Self.rounded(plan.icon * pose.scales[i]))
        }
        let id = pose.hovered.map { plan.slots[$0].id }
        if tag.name.id != id { tag.name.id = id }
        // Slots that left the bar.
        if slots.count > plan.slots.count {
            let ids = Set(plan.slots.map(\.id))
            slots = slots.filter { ids.contains($0.key) }
        }
    }
}
