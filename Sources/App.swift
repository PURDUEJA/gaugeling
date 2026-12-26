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

    var body: some Scene {
        Window("Hardware Monitor", id: "main") {
            Dashboard()
                .frame(minWidth: 860, minHeight: 600)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 960, height: 640)
        .windowStyle(.hiddenTitleBar)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

final class Monitor: ObservableObject {
    @Published var now = Sample()
    @Published var cpuHistory: [Double] = []
    @Published var gpuHistory: [Double] = []

    static let interval = 2.0, historyLength = 60   // two minutes

    private let queue = DispatchQueue(label: "readings", qos: .utility)
    private let timer: DispatchSourceTimer

    init() {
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
