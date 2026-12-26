import Foundation
import IOKit
import IOKit.ps

struct Sample {
    var cpu = 0.0, performanceCores = 0.0, efficiencyCores = 0.0   // 0...1
    var cpuTemp: Double?                                           // °C
    var gpu: Double?                                               // 0...1
    var gpuTemp: Double?
    var memoryUsed = 0.0, memoryTotal = 1.0                        // bytes
    var diskUsed = 0.0, diskTotal = 1.0
    var diskTemp: Double?
    var download = 0.0, upload = 0.0                               // bytes per second
    var battery: Double?                                           // 0...1
    var charging = false
    var batteryTemp: Double?
}

// Apple has no public temperature API. These IOKit functions are what other
// Mac monitoring tools use; they need no admin rights.
@_silgen_name("IOHIDEventSystemClientCreate")
private func HIDClientCreate(_ allocator: CFAllocator?) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventSystemClientSetMatching")
private func HIDClientSetMatching(_ client: AnyObject, _ matching: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices")
private func HIDClientCopyServices(_ client: AnyObject) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty")
private func HIDServiceCopyProperty(_ service: AnyObject, _ key: CFString) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDServiceClientCopyEvent")
private func HIDServiceCopyEvent(_ service: AnyObject, _ type: Int64, _ options: Int32, _ timestamp: Int64) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventGetFloatValue")
private func HIDEventGetFloat(_ event: AnyObject, _ field: Int32) -> Double

final class Temperatures {
    private let client = HIDClientCreate(kCFAllocatorDefault)?.takeRetainedValue()
    private var cpu: [AnyObject] = [], gpu: [AnyObject] = [], disk: [AnyObject] = [], battery: [AnyObject] = []
    private var lastGPU: (value: Double, time: Double)?

    init() {
        guard let client else { return }
        _ = HIDClientSetMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        var die: [AnyObject] = []
        for service in HIDClientCopyServices(client)?.takeRetainedValue() as? [AnyObject] ?? [] {
            guard let name = HIDServiceCopyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String else { continue }
            if name.hasPrefix("pACC") || name.hasPrefix("eACC") { cpu.append(service) }
            else if name.hasPrefix("GPU") { gpu.append(service) }
            else if name.hasPrefix("NAND") { disk.append(service) }
            else if name.hasPrefix("gas gauge") { battery.append(service) }
            else if name.contains("tdie") { die.append(service) }
        }
        if cpu.isEmpty { cpu = die }   // chips that don't name their CPU sensors
    }

    /// The hottest sensor in the group.
    private func hottest(_ services: [AnyObject]) -> Double? {
        services.compactMap { service in
            guard let event = HIDServiceCopyEvent(service, 15, 0, 0)?.takeRetainedValue() else { return nil }
            let value = HIDEventGetFloat(event, 15 << 16)
            // A powered-down sensor reports exactly 30.
            return value > 0 && value < 130 && value != 30 ? value : nil
        }.max()
    }

    func read(into s: inout Sample) {
        s.cpuTemp = hottest(cpu)
        // GPU sensors drop out for a moment even under load, so keep the last value for 10 seconds.
        let now = ProcessInfo.processInfo.systemUptime
        if let value = hottest(gpu) { lastGPU = (value, now) }
        if let last = lastGPU, now - last.time < 10 { s.gpuTemp = last.value }
        s.diskTemp = hottest(disk)
        s.batteryTemp = hottest(battery)
    }
}

/// Call from one queue only: usage and network speed are differences between calls.
final class Reader {
    private let temperatures = Temperatures()
    private let host = mach_host_self()
    private let efficiencyCount = sysctlInt("hw.perflevel1.logicalcpu")
    private var lastTicks: [(busy: UInt32, total: UInt32)] = []
    private var lastNetwork: [String: (down: UInt32, up: UInt32)] = [:]
    private var lastNetworkTime = 0.0

    func read() -> Sample {
        var s = Sample()
        readCPU(&s); readGPU(&s); readMemory(&s); readDisk(&s); readNetwork(&s); readBattery(&s)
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
        s.cpu = average(load[...])
        s.efficiencyCores = average(load.prefix(efficiencyCount))   // macOS lists these first
        s.performanceCores = average(load.dropFirst(efficiencyCount))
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

    private func readBattery(_ s: inout Sample) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let level = d[kIOPSCurrentCapacityKey] as? Double, let full = d[kIOPSMaxCapacityKey] as? Double, full > 0 else { continue }
            s.battery = level / full
            s.charging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
    }
}

private func average(_ values: ArraySlice<Double>) -> Double {
    values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
}

private func sysctlInt(_ name: String) -> Int {
    var value: Int32 = 0, size = MemoryLayout<Int32>.size
    return sysctlbyname(name, &value, &size, nil, 0) == 0 ? Int(value) : 0
}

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
