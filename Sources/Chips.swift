import Foundation
import IOKit

/// Which system-controller sensors hold the CPU and GPU core temperatures on each M-series chip.
/// Apple doesn't document these. The names come from the open-source Stats app
/// (github.com/exelban/stats, MIT licence).
struct ChipSensors {
    var cpu: [String] = [], gpu: [String] = []

    /// `chip` is the full name, such as "Apple M4 Pro". Unknown chips get empty lists.
    init(chip: String) {
        let words = chip.split(separator: " ")
        guard let name = words.first(where: { $0.first == "M" }), let generation = Int(name.dropFirst()) else { return }
        let isBase = words.last == name   // not Pro, Max or Ultra
        let cpu: String, gpu: String
        switch generation {
        case 1:
            cpu = "Tp09 Tp0T Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b"
            gpu = "Tg05 Tg0D Tg0L Tg0T"
        case 2:
            cpu = "Tp1h Tp1t Tp1p Tp1l Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j"
            gpu = "Tg0f Tg0j"
        case 3:
            cpu = "Te05 Te0L Te0P Te0S Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E"
            gpu = "Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A"
        case 4:
            cpu = "Te05 Te0S Te09 Te0H Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e"
            gpu = "Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k" + (isBase ? " Tg0G Tg0H" : " Tg1U Tg1k")
        case 5:
            cpu = "Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y"
            gpu = "Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g"
        case 6:
            cpu = "Tp0j Tp0g Tp09 Tp07 Tp0m Tp0L Tp0I Tp0d Tp0E Tp0G Tp0b Tp05 Te07 Te08 Te09 Te0c Te0h Te0i"
            gpu = "Tg1e Tg0d Tg0c Tg0b Tg1c Tg1d Tg07 Tg1f Tg09 Tg0a Tg1g Tg1h"
        default: return
        }
        self.cpu = cpu.split(separator: " ").map(String.init)
        self.gpu = gpu.split(separator: " ").map(String.init)
    }
}

struct CoreGroup: Equatable {
    let name: String, load: Double
}

/// Average load for each kind of core, fastest kind first.
/// - clusters: each core's type as macOS reports it, in the same order as `load`: E, M or P.
/// Empty if there is a kind of core this app doesn't know, rather than leaving it out.
/// - fastest: macOS's name for the fastest kind: "Performance" up to M4, "Super" from M5.
func coreGroups(clusters: [String], fastest: String?, load: [Double]) -> [CoreGroup] {
    guard clusters.count == load.count, Set(clusters).isSubset(of: ["P", "M", "E"]) else { return [] }
    let fastestName = fastest ?? (clusters.contains("M") ? "Super" : "Performance")
    return [("P", fastestName), ("M", "Performance"), ("E", "Efficiency")].compactMap { type, name in
        let loads = zip(clusters, load).filter { $0.0 == type }.map(\.1)
        return loads.isEmpty ? nil : CoreGroup(name: name, load: loads.reduce(0, +) / Double(loads.count))
    }
}

/// Each core's type, in macOS's core order. Empty if macOS doesn't say.
func readClusters() -> [String] {
    let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
    guard cpus != 0 else { return [] }
    defer { IOObjectRelease(cpus) }
    var iterator: io_iterator_t = 0
    guard IORegistryEntryGetChildIterator(cpus, "IODeviceTree", &iterator) == KERN_SUCCESS else { return [] }
    defer { IOObjectRelease(iterator) }

    var types: [Int: String] = [:]
    while case let cpu = IOIteratorNext(iterator), cpu != 0 {
        defer { IOObjectRelease(cpu) }
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(cpu, key as CFString, nil, 0)?.takeRetainedValue()
        }
        guard let id = property("logical-cpu-id") as? Int, let type = property("cluster-type") as? Data else { continue }
        types[id] = String(decoding: type.prefix { $0 != 0 }, as: UTF8.self)
    }
    let ordered = types.sorted { $0.key < $1.key }
    return ordered.map(\.key) == Array(0..<ordered.count) ? ordered.map(\.value) : []
}

/// Reads sensors from the Mac's system controller (SMC).
final class SMC {
    private var connection: io_connect_t = 0
    private var types: [UInt32: (size: UInt32, type: UInt32)] = [:]

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(connection) }

    /// The value of a decimal sensor, or nil if this Mac doesn't have it.
    func value(_ name: String) -> Double? {
        let key = Self.code(name)
        if types[key] == nil {
            guard let info = call(command: 9, key: key) else { return nil }
            types[key] = (Self.word(info, 28), Self.word(info, 32))
        }
        guard let (size, type) = types[key], size == 4, type == Self.code("flt "),
              let result = call(command: 5, key: key, size: size) else { return nil }
        return Double(Float(bitPattern: Self.word(result, 48)))
    }

    /// Every sensor name starting with `prefix`. Slow, so call it once.
    func names(prefix: String) -> [String] {
        // The number of sensors is stored under "#KEY", most significant byte first.
        guard let count = call(command: 5, key: Self.code("#KEY"), size: 4).map({ Self.word($0, 48).byteSwapped }), count < 10_000 else { return [] }
        return (0..<count).compactMap { index in
            guard let result = call(command: 8, index: index) else { return nil }
            let key = Self.word(result, 0)
            let name = String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: key >> $0) }, as: UTF8.self)
            return name.hasPrefix(prefix) ? name : nil
        }
    }

    // The controller takes and returns an 80-byte record: key at 0, size at 28, type at 32,
    // status at 40, command at 42, index at 44, value at 48.
    private func call(command: UInt8, key: UInt32 = 0, size: UInt32 = 0, index: UInt32 = 0) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: 80), output = input, outputSize = 80
        for (offset, value) in [(0, key), (28, size), (44, index)] {
            withUnsafeBytes(of: value) { input.replaceSubrange(offset..<offset + 4, with: $0) }
        }
        input[42] = command
        guard IOConnectCallStructMethod(connection, 2, input, 80, &output, &outputSize) == KERN_SUCCESS, output[40] == 0 else { return nil }
        return output
    }

    private static func word(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private static func code(_ name: String) -> UInt32 { name.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
