//
//  VolumeService.swift
//  PokeNotch
//
//  A single observable wrapper around the system output volume (CoreAudio). Reads
//  and writes the default output device's main volume + mute and follows changes
//  made by the physical keys, so the notch slider and the OS stay in sync.
//

import Combine
import CoreAudio
import Foundation

@MainActor
final class VolumeService: ObservableObject {
    @Published private(set) var volume: Float = 0.5   // 0…1
    @Published private(set) var isMuted: Bool = false
    /// False when the current output device exposes no settable main volume.
    @Published private(set) var isAvailable: Bool = false

    private var device = AudioDeviceID(kAudioObjectUnknown)
    private var registered: [AudioObjectPropertyAddress] = []
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var propListener: AudioObjectPropertyListenerBlock?

    init() {
        device = Self.defaultOutputDevice()
        refresh()
        installListeners()
    }

    // MARK: - Public control

    func setVolume(_ value: Float) {
        let clamped = max(0, min(1, value))
        volume = clamped
        Self.write(clamped, selector: kAudioDevicePropertyVolumeScalar, on: device)
        if clamped > 0 && isMuted { setMuted(false) }
    }

    func toggleMute() { setMuted(!isMuted) }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        var value: UInt32 = muted ? 1 : 0
        var addr = Self.address(kAudioDevicePropertyMute)
        AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    // MARK: - Reading

    private func refresh() {
        if let v = Self.readVolume(device) {
            volume = v
            isAvailable = true
        } else {
            isAvailable = false
        }
        isMuted = Self.readMute(device)
    }

    // MARK: - Listeners

    private func installListeners() {
        let prop = Self.address(kAudioDevicePropertyVolumeScalar)
        let mute = Self.address(kAudioDevicePropertyMute)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
        }
        propListener = block
        var p = prop, m = mute
        AudioObjectAddPropertyListenerBlock(device, &p, DispatchQueue.main, block)
        AudioObjectAddPropertyListenerBlock(device, &m, DispatchQueue.main, block)

        // Follow default-output-device changes (e.g. plugging AirPods).
        var deviceAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let deviceBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.device = Self.defaultOutputDevice()
                    self.refresh()
                }
            }
        }
        deviceListener = deviceBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &deviceAddr, DispatchQueue.main, deviceBlock
        )
    }

    // MARK: - CoreAudio helpers

    private static func address(_ selector: AudioObjectPropertySelector,
                               element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }

    static func defaultOutputDevice() -> AudioDeviceID {
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device)
        return device
    }

    /// Reads the main volume, falling back to averaging channels 1 & 2.
    private static func readVolume(_ device: AudioDeviceID) -> Float? {
        if let main = read(selector: kAudioDevicePropertyVolumeScalar, on: device, element: kAudioObjectPropertyElementMain) {
            return main
        }
        let left = read(selector: kAudioDevicePropertyVolumeScalar, on: device, element: 1)
        let right = read(selector: kAudioDevicePropertyVolumeScalar, on: device, element: 2)
        let channels = [left, right].compactMap { $0 }
        guard !channels.isEmpty else { return nil }
        return channels.reduce(0, +) / Float(channels.count)
    }

    private static func readMute(_ device: AudioDeviceID) -> Bool {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = address(kAudioDevicePropertyMute)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr else { return false }
        return value != 0
    }

    private static func read(selector: AudioObjectPropertySelector, on device: AudioDeviceID,
                             element: AudioObjectPropertyElement) -> Float? {
        var value: Float = 0
        var size = UInt32(MemoryLayout<Float>.size)
        var addr = address(selector, element: element)
        guard AudioObjectHasProperty(device, &addr),
              AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    /// Writes the main volume, falling back to channels 1 & 2.
    private static func write(_ value: Float, selector: AudioObjectPropertySelector, on device: AudioDeviceID) {
        var v = value
        var main = address(selector, element: kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(device, &main),
           isSettable(device, &main) {
            AudioObjectSetPropertyData(device, &main, 0, nil, UInt32(MemoryLayout<Float>.size), &v)
            return
        }
        for element in AudioObjectPropertyElement(1)...AudioObjectPropertyElement(2) {
            var addr = address(selector, element: element)
            if AudioObjectHasProperty(device, &addr) {
                AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Float>.size), &v)
            }
        }
    }

    private static func isSettable(_ device: AudioDeviceID, _ addr: inout AudioObjectPropertyAddress) -> Bool {
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
    }
}
