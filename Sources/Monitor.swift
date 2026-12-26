import SwiftUI

final class Monitor: ObservableObject {
    static var shared = Monitor()   // replaced only by Tools/Screenshots.swift

    @Published var now = Sample()
    @Published var cpuHistory: [Double] = []
    @Published var gpuHistory: [Double] = []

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
        now = s
        cpuHistory = (cpuHistory + [s.cpu]).suffix(Self.historyLength)
        gpuHistory = (gpuHistory + [s.gpu ?? 0]).suffix(Self.historyLength)
    }
}
