import SwiftUI

enum Metric: String, CaseIterable {
    case cpu = "CPU", gpu = "GPU", memory = "Memory", storage = "Storage", battery = "Battery", network = "Network"
}

/// Small always-live windows on the desktop, one per metric the user picks.
final class Widgets: ObservableObject {
    static let shared = Widgets()
    static let size = NSSize(width: 170, height: 150)

    @Published private(set) var shown: Set<Metric>
    @Published var onTop = UserDefaults.standard.bool(forKey: "widgetsOnTop") {
        didSet {
            UserDefaults.standard.set(onTop, forKey: "widgetsOnTop")
            panels.values.forEach(setLevel)
        }
    }
    var openDashboard: () -> Void = {}   // set by the dashboard, which has access to SwiftUI's openWindow

    private var panels: [Metric: NSPanel] = [:]

    private init() {
        shown = Set((UserDefaults.standard.stringArray(forKey: "widgets") ?? []).compactMap(Metric.init))
    }

    func restore() { shown.forEach(open) }

    func set(_ metric: Metric, shown show: Bool) {
        guard show != shown.contains(metric) else { return }
        if show {
            shown.insert(metric)
            open(metric)
        } else {
            shown.remove(metric)
            panels.removeValue(forKey: metric)?.close()
        }
        UserDefaults.standard.set(shown.map(\.rawValue), forKey: "widgets")
    }

    private func open(_ metric: Metric) {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "\(metric.rawValue) widget"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView = WidgetHostingView(metric: metric)

        let name = "widget-\(metric.rawValue)"
        let restored = panel.setFrameUsingName(name)
        if !restored || !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
            panel.setFrameOrigin(defaultOrigin(metric))
        }
        panel.setFrameAutosaveName(name)

        setLevel(panel)
        panel.orderFrontRegardless()
        panels[metric] = panel
    }

    private func setLevel(_ panel: NSPanel) {
        // Otherwise just above the desktop icons, behind every app window.
        panel.level = onTop ? .floating : NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = onTop ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
                                         : [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.orderFrontRegardless()
    }

    /// Top right of the screen, three to a column.
    private func defaultOrigin(_ metric: Metric) -> NSPoint {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let index = Metric.allCases.firstIndex(of: metric) ?? 0
        return NSPoint(x: screen.maxX - CGFloat(index / 3 + 1) * (Self.size.width + 12),
                       y: screen.maxY - CGFloat(index % 3 + 1) * (Self.size.height + 12))
    }
}

/// Drags the widget from anywhere on it, and shows a menu on right-click.
private final class WidgetHostingView: NSHostingView<WidgetView> {
    private let metric: Metric

    init(metric: Metric) {
        self.metric = metric
        super.init(rootView: WidgetView(metric: metric))
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Hardware Monitor", action: #selector(openDashboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Remove Widget", action: #selector(removeWidget), keyEquivalent: "").target = self
        self.menu = menu
    }

    required init(rootView: WidgetView) { fatalError("use init(metric:)") }
    required init?(coder: NSCoder) { fatalError("use init(metric:)") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func rightMouseDown(with event: NSEvent) {
        if let menu { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    @objc private func openDashboard() { Widgets.shared.openDashboard() }
    @objc private func removeWidget() { Widgets.shared.set(metric, shown: false) }
}

private struct WidgetView: View {
    let metric: Metric
    @ObservedObject private var monitor = Monitor.shared
    @AppStorage("fahrenheit") private var fahrenheit = fahrenheitByDefault

    var body: some View {
        MetricCard(metric: metric, sample: monitor.now, fahrenheit: fahrenheit)
            .frame(width: Widgets.size.width, height: Widgets.size.height)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
    }
}

/// The choices in the dashboard's Widgets button and in the menu bar.
struct WidgetMenuItems: View {
    @ObservedObject private var widgets = Widgets.shared
    @ObservedObject private var monitor = Monitor.shared
    @AppStorage("showInMenuBar") private var showInMenuBar = true

    var body: some View {
        ForEach(Metric.allCases.filter { $0 != .battery || monitor.now.battery != nil }, id: \.self) { metric in
            Toggle(metric.rawValue, isOn: Binding(get: { widgets.shown.contains(metric) },
                                                  set: { widgets.set(metric, shown: $0) }))
        }
        Divider()
        Toggle("Keep Widgets on Top", isOn: $widgets.onTop)
        Toggle("Show in Menu Bar", isOn: $showInMenuBar)
    }
}
