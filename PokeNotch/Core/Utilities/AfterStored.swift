//
//  AfterStored.swift
//  PokeNotch
//
//  @Published sends a new value *before* it stores it. A sink that ignores the
//  value it gets and reads the property back instead sees the old one, so a
//  switch does the opposite of what it says ("Show PokeNotch" on hid the notch,
//  off showed it). `afterStored()` delivers on the next turn of the main queue,
//  when the object already holds the new value.
//

import Combine
import Foundation

extension Publisher {
    /// Delivers once the @Published property already holds the value sent.
    /// The main queue (not `RunLoop.main`) so it also runs while a menu or a
    /// slider is being tracked.
    nonisolated func afterStored() -> Publishers.ReceiveOn<Self, DispatchQueue> {
        receive(on: DispatchQueue.main)
    }
}
