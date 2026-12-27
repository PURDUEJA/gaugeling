import SwiftUI

@main
enum Main {
    static func main() {
        guard CommandLine.arguments.contains("--print") else { return GaugelingApp.main() }
        // Prints one reading in the terminal, for checking against Activity Monitor.
        let reader = Reader()
        _ = reader.read()
        Thread.sleep(forTimeInterval: 1)
        dump(reader.read())
    }
}

struct GaugelingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("menuBarOnly") private var menuBarOnly = false
    @Environment(\.openWindow) private var openWindow
    private let themeSettings = ThemeSettings()

    var body: some Scene {
        // Set here because this runs at every launch. The menus aren't built in menu bar only mode.
        let _ = Widgets.shared.openDashboard = {
            openWindow(id: "main")
            NSApp.windows.filter(\.isMiniaturized).forEach { $0.deminiaturize(nil) }
            NSApp.activate(ignoringOtherApps: true)
        }
        Window("Gaugeling", id: "main") {
            Dashboard()
                .frame(minWidth: 860, minHeight: 600)
                .themed(scenery: true)
        }
        .defaultSize(width: 960, height: 640)
        .windowStyle(.hiddenTitleBar)
        .commands { AppMenus() }

        MenuBarExtra("Gaugeling", systemImage: themeSettings.menuBarIcon, isInserted: $showInMenuBar) {
            MenuBarPanel().themed()
        }
        .menuBarExtraStyle(.window)
        .onChange(of: menuBarOnly) { delegate.applyMenuBarOnly() }
        // With neither a menu bar nor a Dock icon there would be no way back in.
        .onChange(of: showInMenuBar) { if !showInMenuBar { menuBarOnly = false } }
    }
}

private struct AppMenus: Commands {
    var body: some Commands {
        CommandMenu("Theme") { ThemeMenuItems() }
        CommandMenu("Widgets") { WidgetMenuItems() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarOnly: Bool { UserDefaults.standard.bool(forKey: "menuBarOnly") }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if menuBarOnly { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if menuBarOnly { closeDashboard() }
        _ = Monitor.shared   // start reading now, even if no window opens
        Widgets.shared.restore()
    }

    /// Menu bar only: no Dock icon, no place in the app switcher, and no dashboard until it's asked for.
    func applyMenuBarOnly() {
        NSApp.setActivationPolicy(menuBarOnly ? .accessory : .regular)
        guard !menuBarOnly else { return closeDashboard() }
        // Once the Dock icon is back: macOS can hide the app's windows while it makes the switch.
        DispatchQueue.main.async { Widgets.shared.openDashboard() }
    }

    private func closeDashboard() {
        NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }.forEach { $0.close() }
    }

    // The menu bar icon and widgets keep the app running after the dashboard is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let showInMenuBar = UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true
        return !showInMenuBar && Widgets.shared.shown.isEmpty
    }

    // Clicking the Dock icon: widgets count as open windows, so ask for the dashboard explicitly.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if menuBarOnly {
            // Opening the app from Finder makes macOS bring the Dock icon back, so hide it again.
            NSApp.setActivationPolicy(.regular)
            NSApp.setActivationPolicy(.accessory)
        }
        Widgets.shared.openDashboard()
        return true
    }
}
