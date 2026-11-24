//
//  PoketchSystem.swift
//  PokeNotch
//
//  Reads the Mac's live numbers for the Pokétch (CPU, memory, network, battery,
//  heat, fans). Read-only, no permissions needed. Sampled only while the Pokétch
//  is on screen, so it costs nothing in the background.
//

import Foundation
import Darwin
import IOKit
import IOKit.ps

/// One reading of everything the system apps show.
nonisolated struct SystemSnapshot: Sendable, Equatable {
    var cpu: Double = 0
    var memoryUsed: UInt64 = 0
    var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var downPerSecond: Double = 0
    var upPerSecond: Double = 0
    var battery: BatteryReading?
    var heat: HeatStatus = .fine
    /// RPM per fan; empty on fanless Macs (or when the SMC can't be read).
    var fans: [Double] = []
    /// The last minute of CPU readings (oldest first) for the Activity graph.
    var cpuHistory: [Double] = []

    var memoryFraction: Double {
        memoryTotal > 0 ? min(1, Double(memoryUsed) / Double(memoryTotal)) : 0
    }
}

nonisolated struct BatteryReading: Sendable, Equatable {
    var percent: Int
    var charging: Bool
    var pluggedIn: Bool
    /// Minutes to empty (on battery) or to full (charging); nil while macOS estimates.
    var minutesLeft: Int?
}

/// Stateful sampler: CPU and network are deltas between two calls.
nonisolated final class SystemSampler: @unchecked Sendable {
    private var lastTicks: [UInt64]?
    private var lastNet: (down: UInt64, up: UInt64, at: Date)?
    private var history: [Double] = []
    private let smc = SMCReader()

    func sample(now: Date = Date()) -> SystemSnapshot {
        var snap = SystemSnapshot()
        if let ticks = Self.cpuTicks() {
            if let lastTicks { snap.cpu = CPUMath.usage(previous: lastTicks, current: ticks) }
            lastTicks = ticks
        }
        history.append(snap.cpu)
        if history.count > 30 { history.removeFirst(history.count - 30) }
        snap.cpuHistory = history
        snap.memoryUsed = Self.memoryUsed() ?? 0
        if let net = Self.netBytes() {
            if let last = lastNet {
                let seconds = now.timeIntervalSince(last.at)
                snap.downPerSecond = NetMath.rate(previous: last.down, current: net.down, seconds: seconds)
                snap.upPerSecond = NetMath.rate(previous: last.up, current: net.up, seconds: seconds)
            }
            lastNet = (net.down, net.up, now)
        }
        snap.battery = Self.battery()
        snap.heat = HeatStatus.from(thermalState: ProcessInfo.processInfo.thermalState.rawValue)
        snap.fans = smc.fanSpeeds()
        return snap
    }

    /// Aggregate CPU ticks (user, system, idle, nice).
    static func cpuTicks() -> [UInt64]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return [UInt64(t.0), UInt64(t.1), UInt64(t.2), UInt64(t.3)]
    }

    /// "Memory Used" like Activity Monitor: app memory + wired + compressed.
    static func memoryUsed() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.internal_page_count), UInt64(stats.purgeable_count))
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    /// Total bytes in/out over the physical interfaces (en*, no loopback/tunnels).
    static func netBytes() -> (down: UInt64, up: UInt64)? {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return nil }
        defer { freeifaddrs(addrs) }
        var down: UInt64 = 0, up: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            defer { cursor = ifa.pointee.ifa_next }
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.pointee.ifa_data else { continue }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            down += UInt64(stats.ifi_ibytes)
            up += UInt64(stats.ifi_obytes)
        }
        return (down, up)
    }

    static func battery() -> BatteryReading? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (info[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let capacity = info[kIOPSCurrentCapacityKey] as? Int else { continue }
            let max = (info[kIOPSMaxCapacityKey] as? Int) ?? 100
            let percent = max > 0 ? Int((Double(capacity) / Double(max) * 100).rounded()) : capacity
            let plugged = (info[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let charging = (info[kIOPSIsChargingKey] as? Bool) ?? false
            let minutes = charging ? info[kIOPSTimeToFullChargeKey] as? Int : (plugged ? nil : info[kIOPSTimeToEmptyKey] as? Int)
            return BatteryReading(percent: percent, charging: charging, pluggedIn: plugged,
                                  minutesLeft: (minutes ?? -1) > 0 ? minutes : nil)
        }
        return nil
    }
}

// MARK: - SMC

/// Minimal read-only access to the System Management Controller for fan speeds
/// (the same calls tools like Stats use; no admin rights needed to read).
nonisolated final class SMCReader: @unchecked Sendable {
    private var connection: io_connect_t = 0
    private var opened = false
    private var failed = false
    private var fanCount: Int?

    private struct Version { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0, release: UInt16 = 0 }
    private struct PLimit { var version: UInt16 = 0, length: UInt16 = 0, cpu: UInt32 = 0, gpu: UInt32 = 0, mem: UInt32 = 0 }
    private struct KeyInfo { var dataSize: UInt32 = 0, dataType: UInt32 = 0, dataAttributes: UInt8 = 0 }
    private typealias Bytes = (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                               UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
    /// Mirrors the kernel's SMCKeyData_t (80 bytes; `padding` matches C alignment).
    private struct Param {
        var key: UInt32 = 0
        var vers = Version()
        var pLimit = PLimit()
        var keyInfo = KeyInfo()
        var padding: UInt16 = 0
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: Bytes = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    deinit {
        if opened { IOServiceClose(connection) }
    }

    func fanSpeeds() -> [Double] {
        guard open() else { return [] }
        if fanCount == nil {
            fanCount = Int(read("FNum") ?? 0)
        }
        guard let count = fanCount, count > 0 else { return [] }
        return (0..<min(count, 4)).compactMap { read("F\($0)Ac") }.map { max(0, $0) }
    }

    private func open() -> Bool {
        if opened { return true }
        if failed { return false }
        guard MemoryLayout<Param>.size == 80 else { failed = true; return false }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { failed = true; return false }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else {
            failed = true
            return false
        }
        opened = true
        return true
    }

    private func call(_ input: inout Param) -> Param? {
        var output = Param()
        var size = MemoryLayout<Param>.stride
        let result = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Param>.stride, &output, &size)
        guard result == kIOReturnSuccess, output.result == 0 else { return nil }
        return output
    }

    private func read(_ key: String) -> Double? {
        var input = Param()
        input.key = SMCDecode.fourCC(key)
        input.data8 = 9 // kSMCGetKeyInfo
        guard let info = call(&input) else { return nil }
        input.keyInfo.dataSize = info.keyInfo.dataSize
        input.data8 = 5 // kSMCReadKey
        guard let out = call(&input) else { return nil }
        let bytes = withUnsafeBytes(of: out.bytes) { Array($0.prefix(Int(min(32, info.keyInfo.dataSize)))) }
        return SMCDecode.value(type: SMCDecode.string(fourCC: info.keyInfo.dataType), bytes: bytes)
    }
}
