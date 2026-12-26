import Combine
import SwiftUI

final class Monitor: ObservableObject {
    static var shared = Monitor()   // replaced only by Tools/Screenshots.swift

    private(set) var now = Sample()
    private(set) var cpuHistory: [Double] = []
    private(set) var gpuHistory: [Double] = []

    static let interval = 2.0, historyLength = 60   // two minutes

    private let queue = DispatchQueue(label: "readings", qos: .utility)
    private let timer: DispatchSourceTimer

    init(live: Bool = true) {
        timer = DispatchSource.makeTimerSource(queue: queue)
        defer { timer.resume() }
        guard live else { return }
        let reader = Reader()
        queue.async { _ = reader.read() }   // baseline for usage and network speed
        timer.schedule(deadline: .now() + 0.5, repeating: Self.interval, leeway: .milliseconds(200))
        timer.setEventHandler { [weak self] in
            let sample = reader.read()
            DispatchQueue.main.async { self?.add(sample) }
        }
    }

    deinit { timer.cancel() }

    func add(_ s: Sample) {
        objectWillChange.send()
        now = s
        cpuHistory = (cpuHistory + [s.cpu]).suffix(Self.historyLength)
        gpuHistory = (gpuHistory + [s.gpu ?? 0]).suffix(Self.historyLength)
    }
}

/// Redraws one window when there are new readings, but only while that window can be seen.
/// Views that use this read from `Monitor.shared` and need `.updates(feed)`.
final class Feed: ObservableObject {
    fileprivate var isVisible = false {
        didSet { if isVisible && !oldValue { objectWillChange.send() } }   // catch up
    }
    private var subscription: AnyCancellable?

    init() {
        subscription = Monitor.shared.objectWillChange.sink { [weak self] in
            if let self, self.isVisible { self.objectWillChange.send() }
        }
    }
}

extension View {
    func updates(_ feed: Feed) -> some View { background(WindowWatcher(feed: feed)) }
}

/// Tells the feed when its window is closed, minimised, fully covered or on another desktop.
private struct WindowWatcher: NSViewRepresentable {
    let feed: Feed
    func makeNSView(context: Context) -> WatcherView { WatcherView(feed: feed) }
    func updateNSView(_ view: WatcherView, context: Context) {}
}

private final class WatcherView: NSView {
    private let feed: Feed

    init(feed: Feed) {
        self.feed = feed
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // clicks go to the window's own content

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(check), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        // Not straight away: this can run in the middle of a redraw.
        DispatchQueue.main.async { [weak self] in self?.check() }
    }

    @objc private func check() { feed.isVisible = window?.occlusionState.contains(.visible) ?? false }
}
