import SwiftUI

let fahrenheitByDefault = Locale.current.measurementSystem == .us

struct Dashboard: View {
    @ObservedObject private var monitor = Monitor.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.theme) private var theme
    @AppStorage("fahrenheit") private var fahrenheit = fahrenheitByDefault
    private let gpuCores = gpuCoreCount()
    private let chip = sysctlString("machdep.cpu.brand_string")

    var body: some View {
        let s = monitor.now
        VStack(spacing: 16) {
            HStack {
                Text(chip).font(.title2.weight(.semibold))
                Spacer()
                Menu { ThemeMenuItems() } label: { Label("Theme", systemImage: "paintpalette") }
                    .fixedSize()
                Menu { WidgetMenuItems() } label: { Label("Widgets", systemImage: "plus.square.on.square") }
                    .fixedSize()
                    .help("Add small live widgets to your desktop")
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
                         detail: s.gpuTemp == nil ? "Waiting for a temperature reading" : gpuCores.map { "\($0) cores" } ?? " ")
            }

            HStack(spacing: 16) {
                MetricCard(metric: .memory, sample: s, fahrenheit: fahrenheit)
                MetricCard(metric: .storage, sample: s, fahrenheit: fahrenheit)
                if s.battery != nil { MetricCard(metric: .battery, sample: s, fahrenheit: fahrenheit) }
                MetricCard(metric: .network, sample: s, fahrenheit: fahrenheit)
            }
            .frame(height: 150)
        }
        .padding(.horizontal, 24).padding(.bottom, 24).padding(.top, 8)
        .background {
            Group {
                if let decor = theme.scenery { Scenery(decor: decor) } else { theme.background }
            }
            .ignoresSafeArea()
        }
        .onAppear {
            Widgets.shared.openDashboard = {
                openWindow(id: "main")
                NSApp.windows.filter(\.isMiniaturized).forEach { $0.deminiaturize(nil) }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}

/// One small card, used in the dashboard's bottom row and as a desktop widget.
struct MetricCard: View {
    let metric: Metric, sample: Sample, fahrenheit: Bool

    var body: some View {
        let s = sample
        switch metric {
        case .cpu:
            DialCard(title: "CPU", icon: "cpu", load: s.cpu, celsius: s.cpuTemp, fahrenheit: fahrenheit)
        case .gpu:
            DialCard(title: "GPU", icon: "display", load: s.gpu, celsius: s.gpuTemp, fahrenheit: fahrenheit)
        case .memory:
            SmallCard(title: "Memory", icon: "memorychip", value: percent(s.memoryUsed / s.memoryTotal),
                      fraction: s.memoryUsed / s.memoryTotal,
                      detail: "\(gigabytes(s.memoryUsed, 1_073_741_824, 1)) of \(gigabytes(s.memoryTotal, 1_073_741_824, 0))")
        case .storage:
            SmallCard(title: "Storage", icon: "internaldrive", value: percent(s.diskUsed / s.diskTotal),
                      fraction: s.diskUsed / s.diskTotal,
                      detail: "\(gigabytes(s.diskUsed, 1e9, 0)) of \(gigabytes(s.diskTotal, 1e9, 0))",
                      celsius: s.diskTemp, fahrenheit: fahrenheit)
        case .battery:
            SmallCard(title: "Battery", icon: s.charging ? "battery.100.bolt" : "battery.75", value: s.battery.map(percent) ?? "–",
                      fraction: s.battery ?? 0, detail: s.charging ? "Charging" : "Not charging",
                      celsius: s.batteryTemp, fahrenheit: fahrenheit)
        case .network:
            NetworkCard(download: s.download, upload: s.upload)
        }
    }
}

private struct DialCard: View {
    @Environment(\.theme) private var theme
    let title: String, icon: String, load: Double?, celsius: Double?, fahrenheit: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                if let celsius {
                    Text(degrees(celsius, fahrenheit)).font(.headline).monospacedDigit().foregroundStyle(theme.temperature(celsius))
                }
            }
            Dial(label: "Load", text: load.map(percent) ?? "–", fraction: load ?? 0, color: theme.load, compact: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .card()
    }
}

private struct MainCard: View {
    @Environment(\.theme) private var theme
    let title: String, load: Double?, celsius: Double?, fahrenheit: Bool, history: [Double], detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold))
            HStack(spacing: 24) {
                Dial(label: "Load", text: load.map(percent) ?? "–", fraction: load ?? 0, color: theme.load)
                Dial(label: "Temp", text: celsius.map { degrees($0, fahrenheit) } ?? "–",
                     fraction: (celsius ?? 0) / 110, color: theme.temperature(celsius ?? 0))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(detail).font(.callout).foregroundStyle(theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Graph(values: history).frame(height: 54)
                .accessibilityLabel("\(title) load, last two minutes")
        }
        .card()
    }
}

private struct Dial: View {
    @Environment(\.theme) private var theme
    let label: String, text: String, fraction: Double, color: Color
    var compact = false
    private let sweep = 0.75   // three quarters of a circle, open at the bottom

    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: sweep)
                .stroke(theme.track, style: StrokeStyle(lineWidth: compact ? 8 : 11, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: sweep * min(1, max(0.001, fraction)))
                .stroke(arcStyle, style: StrokeStyle(lineWidth: compact ? 8 : 11, lineCap: .round)).rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.5), value: fraction)
            if let decor = theme.dialRider {
                Rider(decor: decor, track: .dial, fraction: fraction, size: compact ? 28 : decor == .koi ? 44 : 40, variant: label == "Load" ? 0 : 1)
                    .padding(-Rider.margin)
            }
            VStack(spacing: 2) {
                Text(text).font(.system(size: compact ? 22 : 34, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Text(label).font(compact ? .caption : .callout).foregroundStyle(theme.secondary)
            }
            .padding(.horizontal, compact ? 12 : 18)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 170)
        .padding(compact ? 4 : 6)
        .accessibilityElement(children: .combine)
    }

    private var arcStyle: AnyShapeStyle {
        guard fraction > 0 else { return AnyShapeStyle(.clear) }
        guard theme.dialRider == .star else { return AnyShapeStyle(color) }
        // Fades in towards the star, like a comet's tail.
        return AnyShapeStyle(AngularGradient(colors: [color.opacity(0.2), color], center: .center,
                                             startAngle: .degrees(-12), endAngle: .degrees(360 * sweep * min(1, fraction))))
    }
}

private struct Graph: View {
    @Environment(\.theme) private var theme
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
                .fill(LinearGradient(colors: [theme.load.opacity(0.35), theme.load.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                Path { $0.addLines(points) }.stroke(theme.load, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .overlay(alignment: .bottom) { theme.track.frame(height: 1) }
    }
}

private struct SmallCard: View {
    @Environment(\.theme) private var theme
    let title: String, icon: String, value: String, fraction: Double, detail: String
    var celsius: Double? = nil
    var fahrenheit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                if let celsius {
                    Text(degrees(celsius, fahrenheit)).font(.headline).monospacedDigit().foregroundStyle(theme.cool)
                }
            }
            Spacer(minLength: 0)
            Text(value).font(.system(size: 28, weight: .semibold)).monospacedDigit()
            Bar(fraction: fraction)
            Text(detail).font(.callout).foregroundStyle(theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .card()
    }
}

struct Bar: View {
    @Environment(\.theme) private var theme
    let fraction: Double

    var body: some View {
        GeometryReader { g in
            Capsule().fill(theme.track)
            Capsule().fill(theme.load).frame(width: max(6, g.size.width * min(1, fraction)))
                .animation(.easeOut(duration: 0.5), value: fraction)
        }
        .frame(height: 6)
        .overlay {
            if let decor = theme.barRider {
                Rider(decor: decor, track: .bar, fraction: fraction, size: 26)
                    .padding(-Rider.margin)
            }
        }
    }
}

private struct NetworkCard: View {
    @Environment(\.theme) private var theme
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
            Text(name).font(.callout).foregroundStyle(theme.secondary)
        }
    }
}

private struct Card: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 12))
    }
}

private extension View {
    func card() -> some View { modifier(Card()) }
}

func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }

func degrees(_ celsius: Double, _ fahrenheit: Bool) -> String {
    "\(Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))°\(fahrenheit ? "F" : "C")"
}

private func gigabytes(_ bytes: Double, _ unit: Double, _ decimals: Int) -> String {
    String(format: "%.\(decimals)f GB", bytes / unit)
}

func speed(_ bytes: Double) -> String {
    bytes >= 1e6 ? String(format: "%.1f MB/s", bytes / 1e6) : String(format: "%.0f KB/s", bytes / 1e3)
}
