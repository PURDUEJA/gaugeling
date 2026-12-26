import Foundation

// Checks what can be checked without owning every Mac. Run with ./test.sh
@main
enum ChipTests {
    static var failures = 0

    static func expect(_ ok: Bool, _ what: String) {
        print(ok ? "ok    " : "FAILED", what)
        if !ok { failures += 1 }
    }

    static func main() {
        for generation in 1...6 {
            for suffix in ["", " Pro", " Max", " Ultra"] {
                let s = ChipSensors(chip: "Apple M\(generation)\(suffix)")
                expect(s.cpu.count >= 8 && s.gpu.count >= 2 && (s.cpu + s.gpu).allSatisfy { $0.count == 4 && $0.first == "T" }
                       && Set(s.cpu).isDisjoint(with: s.gpu), "M\(generation)\(suffix): \(s.cpu.count) CPU and \(s.gpu.count) GPU sensors")
            }
        }
        expect(ChipSensors(chip: "Apple M4").gpu.contains("Tg0G") && !ChipSensors(chip: "Apple M4").gpu.contains("Tg1U"), "M4 base GPU")
        expect(ChipSensors(chip: "Apple M4 Max").gpu.contains("Tg1U") && !ChipSensors(chip: "Apple M4 Max").gpu.contains("Tg0G"), "M4 Max GPU")
        expect(ChipSensors(chip: "Apple M9").cpu.isEmpty, "unknown chip uses the general sensors")

        func groups(_ layout: String, _ fastest: String?, _ load: [Double]) -> [CoreGroup] {
            coreGroups(clusters: layout.map(String.init), fastest: fastest, load: load)
        }
        expect(groups("EEPP", "Performance", [1, 0, 0.5, 0.5]) == [CoreGroup(name: "Performance", load: 0.5), CoreGroup(name: "Efficiency", load: 0.5)], "M1 to M4 cores")
        expect(groups("EPEP", "Performance", [1, 0, 1, 0]) == [CoreGroup(name: "Performance", load: 0), CoreGroup(name: "Efficiency", load: 1)], "Ultra, with core kinds interleaved")
        expect(groups("EEPP", "Super", [0, 0, 1, 1]).map(\.name) == ["Super", "Efficiency"], "M5 cores")
        expect(groups("MMPP", "Super", [0, 0, 1, 1]).map(\.name) == ["Super", "Performance"], "M5 Pro and Max cores")
        expect(groups("EEEEEEPPMMMM", nil, [0, 0, 0, 0, 0, 0, 1, 1, 0.5, 0.5, 0.5, 0.5])
               == [CoreGroup(name: "Super", load: 1), CoreGroup(name: "Performance", load: 0.5), CoreGroup(name: "Efficiency", load: 0)], "M6 cores")
        expect(groups("EP", nil, [1]).isEmpty, "mismatched core list is ignored")
        expect(groups("EPX", nil, [1, 1, 1]).isEmpty, "unknown kind of core is not left out silently")

        // GitHub's build machines are virtual Macs without sensors.
        if CommandLine.arguments.contains("--no-hardware") { finish() }

        // On this Mac.
        let cores = ProcessInfo.processInfo.processorCount
        expect(readClusters().count == cores, "this Mac: all \(cores) cores identified")
        let smc = SMC()
        let all = smc?.names(prefix: "T") ?? []
        expect(all.count > 20, "this Mac: \(all.count) temperature sensors listed")
        expect(all.contains { (10..<130).contains(smc?.value($0) ?? 0) }, "this Mac: system controller gives plausible temperatures")
        expect(smc?.value("Zzzz") == nil, "missing sensor gives nothing")
        for chip in ["Apple M1", "Apple M4 Pro", "Apple M9"] {
            var s = Sample()
            Temperatures(chip: chip).read(into: &s)
            expect((10..<130).contains(s.cpuTemp ?? 0), "this Mac treated as \(chip): CPU \(s.cpuTemp ?? 0)")
        }
        // As if a macOS update had removed the undocumented functions.
        for chip in ["Apple M1", "Apple M9"] {
            var s = Sample()
            Temperatures(chip: chip, hid: nil).read(into: &s)
            expect((10..<130).contains(s.cpuTemp ?? 0), "this Mac treated as \(chip), system controller only: CPU \(s.cpuTemp ?? 0)")
        }
        finish()
    }

    static func finish() -> Never {
        print(failures == 0 ? "All passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
