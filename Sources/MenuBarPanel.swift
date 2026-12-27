import SwiftUI

/// The small panel under the menu bar icon.
struct MenuBarPanel: View {
    @StateObject private var feed = Feed()
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("fahrenheit") private var fahrenheit = fahrenheitByDefault
    @AppStorage("menuBarOnly") private var menuBarOnly = false

    var body: some View {
        let s = Monitor.shared.now
        VStack(spacing: 14) {
            row("CPU", "cpu", s.cpu, s.cpuTemp)
            row("GPU", "display", s.gpu, s.gpuTemp)
            row("Memory", "memorychip", s.memoryUsed / s.memoryTotal, nil)
            row("Storage", "internaldrive", s.diskUsed / s.diskTotal, s.diskTemp)
            if let battery = s.battery {
                row("Battery", s.charging ? "battery.100.bolt" : "battery.75", battery, s.batteryTemp)
            }
            HStack {
                label("Network", "network")
                Spacer()
                Text("↓ \(speed(s.download))   ↑ \(speed(s.upload))").monospacedDigit()
            }
            Divider()
            Toggle(isOn: $menuBarOnly) {
                Text("Menu bar only").frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help("Hides the Dock icon and keeps Gaugeling out of the app switcher")
            HStack {
                Button("Open Gaugeling") {
                    dismiss()
                    Widgets.shared.openDashboard()
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 290)
        .background(theme.background)
        .updates(feed)
    }

    /// Icons vary in width, so give them a fixed column to keep the names aligned.
    private func label(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).frame(width: 22)
            Text(title)
        }
    }

    private func row(_ title: String, _ icon: String, _ fraction: Double?, _ celsius: Double?) -> some View {
        VStack(spacing: 6) {
            HStack {
                label(title, icon)
                Spacer()
                if let celsius {
                    Text(degrees(celsius, fahrenheit)).foregroundStyle(theme.temperature(celsius))
                }
                Text(fraction.map(percent) ?? "–").fontWeight(.semibold).frame(width: 46, alignment: .trailing)
            }
            .monospacedDigit()
            Bar(fraction: fraction ?? 0)
        }
        .accessibilityElement(children: .combine)
    }
}
