import SwiftUI

// Makes the pictures in docs/ with made-up readings, so they show nobody's real Mac.
// Run with ./screenshots.sh. It captures only its own windows, never the desktop.

/// Draws as the active window without taking the keyboard from other apps.
private final class DemoWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

private typealias CaptureWindow = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

@main
enum Screenshots {
    static let folder = URL(fileURLWithPath: CommandLine.arguments[1])

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        UserDefaults.standard.set(false, forKey: "fahrenheit")
        fillReadings()

        for name in ThemeName.allCases {
            UserDefaults.standard.set(name.rawValue, forKey: "theme")
            let slug = name.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
            shoot("theme-\(slug)", size: NSSize(width: 960, height: 640), titled: true,
                  Dashboard(gpuCores: 18, chip: "Apple M3 Pro").themed(scenery: true))
        }
        UserDefaults.standard.set(ThemeName.midnight.rawValue, forKey: "theme")
        shoot("menu-bar-panel", size: nil, titled: false,
              MenuBarPanel().themed().clipShape(RoundedRectangle(cornerRadius: 12)))
        shoot("widgets", size: nil, titled: false, HStack(spacing: 14) {
            ForEach([Metric.cpu, .gpu, .memory, .network], id: \.self) {
                MetricCard(metric: $0, sample: Monitor.shared.now, fahrenheit: false)
                    .frame(width: Widgets.size.width, height: Widgets.size.height)
            }
        }.themed())
        UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
    }

    static func fillReadings() {
        Monitor.shared = Monitor(live: false)
        for i in 0..<Monitor.historyLength {
            let t = Double(i)
            var s = Sample()
            s.cpu = 0.34 + 0.13 * sin(t / 5) + 0.07 * sin(t / 1.7)
            s.gpu = 0.52 + 0.16 * sin(t / 8 + 1) + 0.05 * sin(t / 2.3)
            s.cores = [CoreGroup(name: "Performance", load: 0.26), CoreGroup(name: "Efficiency", load: 0.22)]
            s.cpuTemp = 61
            s.gpuTemp = 56
            s.memoryUsed = 11.2 * 1_073_741_824
            s.memoryTotal = 18 * 1_073_741_824
            s.diskUsed = 291e9
            s.diskTotal = 512e9
            s.diskTemp = 41
            s.download = 12.4e6
            s.upload = 1.8e6
            s.battery = 0.84
            s.batteryTemp = 32
            Monitor.shared.add(s)
        }
    }

    static func shoot(_ name: String, size: NSSize?, titled: Bool, _ view: some View) {
        let host = NSHostingView(rootView: view)
        let window = DemoWindow(contentRect: NSRect(origin: NSPoint(x: 200, y: 120), size: size ?? host.fittingSize),
                                styleMask: titled ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.borderless],
                                backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        if !titled {
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
        }
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 2))   // let it draw and the animations start

        // Not in the current SDK, but still the simplest way for an app to picture its own window.
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { fatalError("capture unavailable") }
        let capture = unsafeBitCast(symbol, to: CaptureWindow.self)
        // 8: only this window. 1 | 8: leave out the shadow, full resolution.
        guard let image = capture(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue(),
              // Redrawn in sRGB, so the file doesn't carry this display's colour profile.
              let canvas = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let clean = { canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)); return canvas.makeImage() }(),
              let png = NSBitmapImageRep(cgImage: clean).representation(using: .png, properties: [:]) else { fatalError("could not capture \(name)") }
        try! png.write(to: folder.appendingPathComponent("\(name).png"))
        print(name, image.width, "×", image.height)
        window.close()
    }
}
