import SwiftUI

@main
enum Main {
    static func main() {
        guard CommandLine.arguments.contains("--print") else { return HardwareMonitorApp.main() }
        // Prints one reading in the terminal, for checking against Activity Monitor.
        let reader = Reader()
        _ = reader.read()
        Thread.sleep(forTimeInterval: 1)
        dump(reader.read())
    }
}

struct HardwareMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    private let themeSettings = ThemeSettings()

    var body: some Scene {
        Window("Hardware Monitor", id: "main") {
            Dashboard()
                .frame(minWidth: 860, minHeight: 600)
                .themed(scenery: true)
        }
        .defaultSize(width: 960, height: 640)
        .windowStyle(.hiddenTitleBar)
        .commands { AppMenus() }

        MenuBarExtra("Hardware Monitor", systemImage: themeSettings.menuBarIcon, isInserted: $showInMenuBar) {
            MenuBarPanel().themed()
        }
        .menuBarExtraStyle(.window)
    }
}

private struct AppMenus: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // The menus exist from launch, even when macOS starts the app without its window.
        let _ = Widgets.shared.openDashboard = {
            openWindow(id: "main")
            NSApp.windows.filter(\.isMiniaturized).forEach { $0.deminiaturize(nil) }
            NSApp.activate(ignoringOtherApps: true)
        }
        CommandMenu("Theme") { ThemeMenuItems() }
        CommandMenu("Widgets") { WidgetMenuItems() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { Widgets.shared.restore() }

    // The menu bar icon and widgets keep the app running after the dashboard is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let showInMenuBar = UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true
        return !showInMenuBar && Widgets.shared.shown.isEmpty
    }

    // Clicking the Dock icon: widgets count as open windows, so ask for the dashboard explicitly.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        Widgets.shared.openDashboard()
        return true
    }
}

final class Monitor: ObservableObject {
    static let shared = Monitor()

    @Published var now = Sample()
    @Published var cpuHistory: [Double] = []
    @Published var gpuHistory: [Double] = []

    static let interval = 2.0, historyLength = 60   // two minutes

    private let queue = DispatchQueue(label: "readings", qos: .utility)
    private let timer: DispatchSourceTimer

    private init() {
        let reader = Reader()
        timer = DispatchSource.makeTimerSource(queue: queue)
        queue.async { _ = reader.read() }   // baseline for usage and network speed
        timer.schedule(deadline: .now() + 0.5, repeating: Self.interval, leeway: .milliseconds(200))
        timer.setEventHandler { [weak self] in
            let sample = reader.read()
            DispatchQueue.main.async { self?.add(sample) }
        }
        timer.resume()
    }

    deinit { timer.cancel() }

    private func add(_ s: Sample) {
        now = s
        cpuHistory = (cpuHistory + [s.cpu]).suffix(Self.historyLength)
        gpuHistory = (gpuHistory + [s.gpu ?? 0]).suffix(Self.historyLength)
    }
}
