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
    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = Monitor.shared   // start reading now, even if no window opens
        Widgets.shared.restore()
    }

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
