import Foundation
import IOKit
import IOKit.ps

struct Sample {
    var cpu = 0.0                                                  // 0...1
    var cores: [CoreGroup] = []                                    // fastest kind first
    var cpuTemp: Double?                                           // °C
    var gpu: Double?                                               // 0...1
    var gpuTemp: Double?
    var hasGPUSensor = true
    var memoryUsed = 0.0, memoryTotal = 1.0                        // bytes
    var diskUsed = 0.0, diskTotal = 1.0
    var diskTemp: Double?
    var download = 0.0, upload = 0.0                               // bytes per second
    var battery: Double?                                           // 0...1
    var charging = false
    var batteryTemp: Double?
}

/// Apple has no public temperature API. These IOKit functions are what other Mac monitoring
/// tools use; they need no admin rights. They are looked up while running, so if a macOS update
/// removes one, the app loses some temperatures instead of failing to open.
struct HIDFunctions {
    typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    typealias SetMatching = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    typealias CopyServices = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    typealias CopyProperty = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    typealias CopyEvent = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    typealias GetFloat = @convention(c) (CFTypeRef, Int32) -> Double

    let create: Create, setMatching: SetMatching, copyServices: CopyServices
    let copyProperty: CopyProperty, copyEvent: CopyEvent, getFloat: GetFloat

    init?() {
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let create = dlsym(library, "IOHIDEventSystemClientCreate"),
              let setMatching = dlsym(library, "IOHIDEventSystemClientSetMatching"),
              let copyServices = dlsym(library, "IOHIDEventSystemClientCopyServices"),
              let copyProperty = dlsym(library, "IOHIDServiceClientCopyProperty"),
              let copyEvent = dlsym(library, "IOHIDServiceClientCopyEvent"),
              let getFloat = dlsym(library, "IOHIDEventGetFloatValue") else { return nil }
        self.create = unsafeBitCast(create, to: Create.self)
        self.setMatching = unsafeBitCast(setMatching, to: SetMatching.self)
        self.copyServices = unsafeBitCast(copyServices, to: CopyServices.self)
        self.copyProperty = unsafeBitCast(copyProperty, to: CopyProperty.self)
        self.copyEvent = unsafeBitCast(copyEvent, to: CopyEvent.self)
        self.getFloat = unsafeBitCast(getFloat, to: GetFloat.self)
    }
}

/// M1 names its CPU and GPU sensors in the HID system. Later chips mostly don't, so the
/// system controller is asked next, using the names known for that chip.
final class Temperatures {
    private let hid: HIDFunctions?
    private let client: CFTypeRef?
    private let smc = SMC()
    private var cpu: [AnyObject] = [], gpu: [AnyObject] = [], disk: [AnyObject] = [], battery: [AnyObject] = [], die: [AnyObject] = []
    private var cpuKeys: [String] = [], gpuKeys: [String] = [], otherCPUKeys: [String] = [], otherGPUKeys: [String] = []
    private var lastGPU: (value: Double, time: Double)?

    init(chip: String = sysctlString("machdep.cpu.brand_string"), hid: HIDFunctions? = HIDFunctions()) {
        self.hid = hid
        client = hid?.create(kCFAllocatorDefault)?.takeRetainedValue()
        if let hid, let client {
            _ = hid.setMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
            for service in hid.copyServices(client)?.takeRetainedValue() as? [AnyObject] ?? [] {
                guard let name = hid.copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String else { continue }
                if name.hasPrefix("pACC") || name.hasPrefix("eACC") { cpu.append(service) }
                else if name.hasPrefix("GPU") { gpu.append(service) }
                else if name.hasPrefix("NAND") { disk.append(service) }
                else if name.hasPrefix("gas gauge") { battery.append(service) }
                else if name.contains("tdie") { die.append(service) }
            }
        }
        let known = ChipSensors(chip: chip)
        cpuKeys = known.cpu.filter { smc?.value($0) != nil }
        gpuKeys = known.gpu.filter { smc?.value($0) != nil }
        // A chip newer than the list: use whatever sensors its controller has for the same parts.
        let needsCPU = cpu.isEmpty && cpuKeys.isEmpty, needsGPU = gpu.isEmpty && gpuKeys.isEmpty
        if needsCPU || needsGPU {
            let names = smc?.names(prefix: "T").filter { smc?.value($0) != nil } ?? []
            if needsCPU { otherCPUKeys = names.filter { $0.hasPrefix("Tp") || $0.hasPrefix("Te") } }
            if needsGPU { otherGPUKeys = names.filter { $0.hasPrefix("Tg") } }
        }
    }

    private static func isReal(_ celsius: Double) -> Bool { celsius > 10 && celsius < 130 }

    /// The hottest sensor in the group.
    private func hottest(_ services: [AnyObject]) -> Double? {
        services.compactMap { service in
            guard let hid, let event = hid.copyEvent(service, 15, 0, 0)?.takeRetainedValue() else { return nil }
            let value = hid.getFloat(event, 15 << 16)
            return Self.isReal(value) && value != 30 ? value : nil   // a powered-down sensor reports exactly 30
        }.max()
    }

    private func readings(_ keys: [String]) -> [Double] {
        keys.compactMap { smc?.value($0) }.filter(Self.isReal)
    }

    /// Some unlisted sensors may be limits rather than readings, so these are averaged.
    private func average(_ keys: [String]) -> Double? {
        let values = readings(keys)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    func read(into s: inout Sample) {
        s.cpuTemp = hottest(cpu) ?? readings(cpuKeys).max() ?? hottest(die) ?? average(otherCPUKeys)
        s.diskTemp = hottest(disk) ?? readings(["TH0x"]).max()
        s.batteryTemp = hottest(battery) ?? readings(["TB1T", "TB2T"]).max()

        let gpuNow = hottest(gpu) ?? readings(gpuKeys).max() ?? average(otherGPUKeys)
        // The chip often leaves 15 seconds or more between GPU readings, even under load.
        let now = ProcessInfo.processInfo.systemUptime
        if let gpuNow { lastGPU = (gpuNow, now) }
        if let last = lastGPU, now - last.time < 60 { s.gpuTemp = last.value }
        s.hasGPUSensor = !(gpu.isEmpty && gpuKeys.isEmpty && otherGPUKeys.isEmpty)
    }
}

/// Call from one queue only: usage and network speed are differences between calls.
final class Reader {
    private let temperatures = Temperatures()
    private let host = mach_host_self()
    private let clusters = readClusters()
    private let fastestCores = sysctlString("hw.perflevel0.name")
    private var lastTicks: [(busy: UInt32, total: UInt32)] = []
    private var lastNetwork: [String: (down: UInt32, up: UInt32)] = [:]
    private var lastNetworkTime = 0.0

    func read() -> Sample {
        var s = Sample()
        readCPU(&s); readGPU(&s); readMemory(&s); readDisk(&s); readNetwork(&s)
        if let battery = readBattery() { (s.battery, s.charging) = (battery.level, battery.charging) }
        temperatures.read(into: &s)
        return s
    }

    private func readCPU(_ s: inout Sample) {
        var count: natural_t = 0, info: processor_info_array_t?, size: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &size) == KERN_SUCCESS, let info else { return }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(size) * 4) }

        let ticks = (0..<Int(count)).map { core -> (busy: UInt32, total: UInt32) in
            let t = (0..<4).map { UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + $0]) }
            let busy = t[Int(CPU_STATE_USER)] &+ t[Int(CPU_STATE_SYSTEM)] &+ t[Int(CPU_STATE_NICE)]
            return (busy, busy &+ t[Int(CPU_STATE_IDLE)])
        }
        defer { lastTicks = ticks }
        guard lastTicks.count == ticks.count else { return }

        let load = zip(ticks, lastTicks).map { now, last -> Double in
            let total = now.total &- last.total
            return total == 0 ? 0 : min(1, Double(now.busy &- last.busy) / Double(total))
        }
        s.cpu = load.isEmpty ? 0 : load.reduce(0, +) / Double(load.count)
        s.cores = coreGroups(clusters: clusters, fastest: fastestCores.isEmpty ? nil : fastestCores, load: load)
    }

    private func readGPU(_ s: inout Sample) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?
                .takeRetainedValue() as? [String: Any]
            if let used = stats?["Device Utilization %"] as? Double { s.gpu = max(s.gpu ?? 0, min(1, used / 100)) }
        }
    }

    private func readMemory(_ s: inout Sample) {
        s.memoryTotal = Double(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(host, HOST_VM_INFO64, $0, &size) }
        }
        guard result == KERN_SUCCESS else { return }
        // Same sum as "Memory Used" in Activity Monitor: app + wired + compressed.
        let pages = Double(stats.internal_page_count) - Double(stats.purgeable_count)
            + Double(stats.wire_count) + Double(stats.compressor_page_count)
        s.memoryUsed = pages * Double(vm_kernel_page_size)
    }

    private func readDisk(_ s: inout Sample) {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage else { return }
        s.diskTotal = Double(total)
        s.diskUsed = Double(total) - Double(free)
    }

    private func readNetwork(_ s: inout Sample) {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return }
        defer { freeifaddrs(list) }

        var current: [String: (down: UInt32, up: UInt32)] = [:]
        var down = 0.0, up = 0.0
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let i = entry?.pointee, i.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), let data = i.ifa_data else { continue }
            let name = String(cString: i.ifa_name)
            guard name.hasPrefix("en") else { continue }   // Wi-Fi and Ethernet; VPN traffic already passes through these
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            current[name] = (d.ifi_ibytes, d.ifi_obytes)
            if let last = lastNetwork[name] {
                down += Double(d.ifi_ibytes &- last.down)   // counters wrap at 4 GB
                up += Double(d.ifi_obytes &- last.up)
            }
        }
        let now = ProcessInfo.processInfo.systemUptime
        if lastNetworkTime > 0, now > lastNetworkTime {
            s.download = down / (now - lastNetworkTime)
            s.upload = up / (now - lastNetworkTime)
        }
        lastNetwork = current
        lastNetworkTime = now
    }
}

/// The built-in battery's level (0...1) and whether it's charging. Nil on Macs without one.
func readBattery() -> (level: Double, charging: Bool)? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for source in sources {
        guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
              d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let level = d[kIOPSCurrentCapacityKey] as? Double, let full = d[kIOPSMaxCapacityKey] as? Double, full > 0 else { continue }
        return (level / full, d[kIOPSIsChargingKey] as? Bool ?? false)
    }
    return nil
}

var hasBattery: Bool { readBattery() != nil }

func sysctlString(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
    var buffer = [CChar](repeating: 0, count: size)
    sysctlbyname(name, &buffer, &size, nil, 0)
    return String(cString: buffer)
}

func gpuCoreCount() -> Int? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    return IORegistryEntryCreateCFProperty(service, "gpu-core-count" as CFString, nil, 0)?.takeRetainedValue() as? Int
}
