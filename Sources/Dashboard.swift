import SwiftUI

private enum Theme {
    static let background = Color(red: 0.075, green: 0.075, blue: 0.095)
    static let card = Color(red: 0.118, green: 0.118, blue: 0.149)
    static let track = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.62)
    static let load = Color(red: 0.55, green: 0.36, blue: 1.0)
    static let cool = Color(red: 0.20, green: 0.78, blue: 0.82)
    static let warm = Color(red: 1.0, green: 0.70, blue: 0.25)
    static let hot = Color(red: 1.0, green: 0.36, blue: 0.38)

    static func temperature(_ celsius: Double) -> Color {
        celsius >= 95 ? hot : celsius >= 80 ? warm : cool
    }
}

struct Dashboard: View {
    @StateObject private var monitor = Monitor()
    @AppStorage("fahrenheit") private var fahrenheit = Locale.current.measurementSystem == .us
    private let gpuCores = gpuCoreCount()
    private let chip = sysctlString("machdep.cpu.brand_string")

    var body: some View {
        let s = monitor.now
        VStack(spacing: 16) {
            HStack {
                Text(chip).font(.title2.weight(.semibold))
                Spacer()
                Picker("Temperature unit", selection: $fahrenheit) {
                    Text("°C").tag(false)
                    Text("°F").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }

            HStack(spacing: 16) {
                MainCard(title: "CPU", load: s.cpu, celsius: s.cpuTemp, fahrenheit: fahrenheit, history: monitor.cpuHistory,
                         detail: "Performance cores \(percent(s.performanceCores))   ·   Efficiency cores \(percent(s.efficiencyCores))")
                MainCard(title: "GPU", load: s.gpu, celsius: s.gpuTemp, fahrenheit: fahrenheit, history: monitor.gpuHistory,
                         detail: s.gpuTemp == nil ? "Temperature sensor is asleep" : gpuCores.map { "\($0) cores" } ?? " ")
            }

            HStack(spacing: 16) {
                SmallCard(title: "Memory", icon: "memorychip", value: percent(s.memoryUsed / s.memoryTotal),
                          fraction: s.memoryUsed / s.memoryTotal,
                          detail: "\(gigabytes(s.memoryUsed, 1_073_741_824, 1)) of \(gigabytes(s.memoryTotal, 1_073_741_824, 0))")
                SmallCard(title: "Storage", icon: "internaldrive", value: percent(s.diskUsed / s.diskTotal),
                          fraction: s.diskUsed / s.diskTotal,
                          detail: "\(gigabytes(s.diskUsed, 1e9, 0)) of \(gigabytes(s.diskTotal, 1e9, 0))",
                          celsius: s.diskTemp, fahrenheit: fahrenheit)
                if let battery = s.battery {
                    SmallCard(title: "Battery", icon: s.charging ? "battery.100.bolt" : "battery.75", value: percent(battery),
                              fraction: battery, detail: s.charging ? "Charging" : "Not charging",
                              celsius: s.batteryTemp, fahrenheit: fahrenheit)
                }
                NetworkCard(download: s.download, upload: s.upload)
            }
            .frame(height: 150)
        }
        .padding(.horizontal, 24).padding(.bottom, 24).padding(.top, 8)
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(.white)
    }
}

private struct MainCard: View {
    let title: String, load: Double?, celsius: Double?, fahrenheit: Bool, history: [Double], detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold))
            HStack(spacing: 24) {
                Dial(label: "Load", text: load.map(percent) ?? "–", fraction: load ?? 0, color: Theme.load)
                Dial(label: "Temp", text: celsius.map { degrees($0, fahrenheit) } ?? "–",
                     fraction: (celsius ?? 0) / 110, color: Theme.temperature(celsius ?? 0))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(detail).font(.callout).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Graph(values: history).frame(height: 54)
                .accessibilityLabel("\(title) load, last two minutes")
        }
        .card()
    }
}

private struct Dial: View {
    let label: String, text: String, fraction: Double, color: Color
    private let sweep = 0.75   // three quarters of a circle, open at the bottom

    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: sweep)
                .stroke(Theme.track, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: sweep * min(1, max(0.001, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.5), value: fraction)
            VStack(spacing: 2) {
                Text(text).font(.system(size: 34, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Text(label).font(.callout).foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 18)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 170)
        .padding(6)
        .accessibilityElement(children: .combine)
    }
}

private struct Graph: View {
    let values: [Double]   // 0...1, newest last

    var body: some View {
        GeometryReader { g in
            let step = g.size.width / CGFloat(Monitor.historyLength - 1)
            let points = values.enumerated().map { i, v in
                CGPoint(x: g.size.width - CGFloat(values.count - 1 - i) * step, y: (1 - v) * (g.size.height - 2) + 1)
            }
            if let first = points.first, let last = points.last {
                Path { p in
                    p.move(to: CGPoint(x: first.x, y: g.size.height))
                    points.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: last.x, y: g.size.height))
                }
                .fill(LinearGradient(colors: [Theme.load.opacity(0.35), Theme.load.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                Path { $0.addLines(points) }.stroke(Theme.load, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .overlay(alignment: .bottom) { Theme.track.frame(height: 1) }
    }
}

private struct SmallCard: View {
    let title: String, icon: String, value: String, fraction: Double, detail: String
    var celsius: Double? = nil
    var fahrenheit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                if let celsius {
                    Text(degrees(celsius, fahrenheit)).font(.headline).monospacedDigit().foregroundStyle(Theme.cool)
                }
            }
            Spacer(minLength: 0)
            Text(value).font(.system(size: 28, weight: .semibold)).monospacedDigit()
            GeometryReader { g in
                Capsule().fill(Theme.track)
                Capsule().fill(Theme.load).frame(width: max(6, g.size.width * min(1, fraction)))
            }
            .frame(height: 6)
            Text(detail).font(.callout).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .card()
    }
}

private struct NetworkCard: View {
    let download: Double, upload: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Network", systemImage: "network").font(.headline)
            Spacer(minLength: 0)
            row("Download", download)
            row("Upload", upload)
        }
        .card()
    }

    private func row(_ name: String, _ rate: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(speed(rate)).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1)
            Text(name).font(.callout).foregroundStyle(Theme.secondary)
        }
    }
}

private extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
    }
}

private func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }

private func degrees(_ celsius: Double, _ fahrenheit: Bool) -> String {
    "\(Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))°\(fahrenheit ? "F" : "C")"
}

private func gigabytes(_ bytes: Double, _ unit: Double, _ decimals: Int) -> String {
    String(format: "%.\(decimals)f GB", bytes / unit)
}

private func speed(_ bytes: Double) -> String {
    bytes >= 1e6 ? String(format: "%.1f MB/s", bytes / 1e6) : String(format: "%.0f KB/s", bytes / 1e3)
}
