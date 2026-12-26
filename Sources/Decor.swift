import SwiftUI

// The koi and star extras. They are Core Animation layers, which macOS animates
// outside this app, so they barely affect the CPU load the app is measuring.

private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

private func loop(_ keyPath: String, from: Any, to: Any, _ duration: Double, delay: Double = 0, reverses: Bool = true) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: keyPath)
    a.fromValue = from
    a.toValue = to
    a.duration = duration
    a.autoreverses = reverses
    a.repeatCount = .infinity
    a.timeOffset = delay
    a.timingFunction = CAMediaTimingFunction(name: reverses ? .easeInEaseOut : .easeOut)
    a.isRemovedOnCompletion = false
    return a
}

private func withoutAnimation(_ body: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    body()
    CATransaction.commit()
}

private func drawImage(_ width: Int, _ height: Int, scale: CGFloat = 1, _ body: (CGContext) -> Void) -> CGImage? {
    guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    c.scaleBy(x: scale, y: scale)
    body(c)
    return c.makeImage()
}

private func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Seeded, so the scenery looks the same every time.
private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Koi

/// A koi seen from above, on a 100 × 50 canvas, swimming right.
private struct KoiArt {
    let body: CGImage?, tail: CGImage?

    static let all = [
        KoiArt(base: 0xFFF6EC, patch: 0xF4511E, patches: [(80, 27, 13, 10), (56, 22, 11, 9), (38, 27, 6, 6)]),    // white and red
        KoiArt(base: 0xFF9A3C, patch: 0xFFD08A, patches: [(66, 25, 18, 3), (86, 25, 6, 4)]),                      // gold
        KoiArt(base: 0xFFF6EC, patch: 0x2B2B33, patches: [(68, 32, 10, 6), (47, 21, 8, 6), (84, 19, 5, 4)]),      // white and black
        KoiArt(base: 0xF4511E, patch: 0xFFF6EC, patches: [(72, 33, 9, 5), (50, 19, 9, 5)]),                       // red and white
    ]

    private init(base: UInt32, patch: UInt32, patches: [(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat)]) {
        body = drawImage(400, 200, scale: 4) { c in
            c.setFillColor(rgb(base, 0.72))
            for side: CGFloat in [1, -1] {   // side fins
                func y(_ v: CGFloat) -> CGFloat { 25 + side * v }
                for (x, size) in [(CGFloat(80), CGFloat(1)), (52, 0.55)] {
                    c.move(to: CGPoint(x: x, y: y(9 * (size + 0.3) / 1.3)))
                    c.addQuadCurve(to: CGPoint(x: x - 24 * size, y: y(9 + 14 * size)), control: CGPoint(x: x - 2, y: y(9 + 15 * size)))
                    c.addQuadCurve(to: CGPoint(x: x - 13 * size, y: y(6)), control: CGPoint(x: x - 20 * size, y: y(9)))
                    c.fillPath()
                }
            }
            let shape = CGMutablePath()
            shape.move(to: CGPoint(x: 99, y: 25))
            shape.addCurve(to: CGPoint(x: 24, y: 25), control1: CGPoint(x: 97, y: 44), control2: CGPoint(x: 58, y: 37))
            shape.addCurve(to: CGPoint(x: 99, y: 25), control1: CGPoint(x: 58, y: 13), control2: CGPoint(x: 97, y: 6))
            c.addPath(shape)
            c.clip()
            c.setFillColor(rgb(base))
            c.fill(CGRect(x: 0, y: 0, width: 100, height: 50))
            c.setFillColor(rgb(patch))
            for p in patches { c.fillEllipse(in: CGRect(x: p.x - p.rx, y: p.y - p.ry, width: p.rx * 2, height: p.ry * 2)) }
            c.setStrokeColor(rgb(0x000000, 0.13))   // back fin
            c.setLineWidth(2)
            c.setLineCap(.round)
            c.move(to: CGPoint(x: 72, y: 25))
            c.addLine(to: CGPoint(x: 40, y: 25))
            c.strokePath()
            c.setFillColor(rgb(0x1A1A20))
            for y: CGFloat in [32, 18] { c.fillEllipse(in: CGRect(x: 89, y: y - 1.6, width: 3.2, height: 3.2)) }
        }
        tail = drawImage(400, 200, scale: 4) { c in
            c.setFillColor(rgb(base, 0.85))
            c.move(to: CGPoint(x: 32, y: 25))
            c.addCurve(to: CGPoint(x: 1, y: 42), control1: CGPoint(x: 22, y: 27), control2: CGPoint(x: 14, y: 42))
            c.addQuadCurve(to: CGPoint(x: 1, y: 8), control: CGPoint(x: 15, y: 25))
            c.addCurve(to: CGPoint(x: 32, y: 25), control1: CGPoint(x: 14, y: 8), control2: CGPoint(x: 22, y: 23))
            c.fillPath()
        }
    }
}

private func koiLayer(_ variant: Int, length: CGFloat) -> CALayer {
    let art = KoiArt.all[variant % KoiArt.all.count]
    let koi = CALayer()
    koi.bounds = CGRect(x: 0, y: 0, width: length, height: length / 2)
    let tail = CALayer(), body = CALayer()
    for (layer, image) in [(tail, art.tail), (body, art.body)] {
        layer.contents = image
        layer.minificationFilter = .trilinear
        layer.frame = koi.bounds
        koi.addSublayer(layer)
    }
    tail.anchorPoint = CGPoint(x: 0.3, y: 0.5)
    tail.frame = koi.bounds
    if !reduceMotion {
        tail.add(loop("transform.rotation.z", from: -0.35, to: 0.35, 0.55), forKey: "swish")
        body.add(loop("transform.rotation.z", from: 0.05, to: -0.05, 0.55), forKey: "sway")
    }
    return koi
}

private func rippleLayer(diameter: CGFloat, delay: Double, period: Double) -> CALayer {
    let ring = CAShapeLayer()
    ring.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
    ring.fillColor = nil
    ring.strokeColor = rgb(0xBFF3EA, 0.5)
    ring.lineWidth = 1
    ring.opacity = 0
    if !reduceMotion {
        ring.add(loop("transform.scale", from: 0.2, to: 1, period, delay: delay, reverses: false), forKey: "grow")
        ring.add(loop("opacity", from: 0.8, to: 0, period, delay: delay, reverses: false), forKey: "fade")
    }
    return ring
}

// MARK: - Stars

private func starPath(center: CGPoint, radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for i in 0..<10 {
        let r = i.isMultiple(of: 2) ? radius : radius * 0.5
        let angle = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
        let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
        i == 0 ? path.move(to: point) : path.addLine(to: point)
    }
    path.closeSubpath()
    return path
}

private let starImage = drawImage(256, 256) { c in
    c.setShadow(offset: .zero, blur: 50, color: rgb(0xFFE9A8))
    c.setFillColor(rgb(0xFFF3C9))
    c.setStrokeColor(rgb(0xFFF3C9))
    c.setLineWidth(18)
    c.setLineJoin(.round)   // rounds the points
    c.addPath(starPath(center: CGPoint(x: 128, y: 124), radius: 72))
    c.drawPath(using: .fillStroke)
}

private func starLayer(size: CGFloat) -> CALayer {
    let star = CALayer()
    star.bounds = CGRect(x: 0, y: 0, width: size, height: size)
    star.contents = starImage
    star.minificationFilter = .trilinear
    if !reduceMotion { star.add(loop("transform.scale", from: 0.9, to: 1.12, 1.4), forKey: "twinkle") }
    return star
}

// MARK: - Riders: the koi or star at the tip of a dial or bar

struct Rider: NSViewRepresentable {
    enum Track { case dial, bar }
    /// Extra room around the dial or bar so the rider isn't cut off at the edges.
    static let margin: CGFloat = 16

    let decor: Decor, track: Track, fraction: Double, size: CGFloat
    var variant = 0

    func makeNSView(context: Context) -> RiderView { RiderView() }
    func updateNSView(_ view: RiderView, context: Context) { view.show(self) }
}

final class RiderView: NSView {
    private let pivot = CALayer(), holder = CALayer()
    private var rider: Rider?

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        layer?.addSublayer(pivot)
        pivot.addSublayer(holder)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // clicks go to what is underneath

    func show(_ new: Rider) {
        let old = rider
        rider = new
        withoutAnimation {
            if old?.decor != new.decor || old?.size != new.size { rebuild(new) }
            place(from: old?.fraction)
        }
    }

    override func layout() {
        super.layout()
        withoutAnimation { place(from: nil) }
    }

    private func rebuild(_ r: Rider) {
        holder.sublayers = nil
        switch r.decor {
        case .koi:
            if r.track == .dial { holder.addSublayer(rippleLayer(diameter: r.size * 1.5, delay: 0, period: 3)) }
            holder.addSublayer(koiLayer(r.variant, length: r.size))
        case .star:
            if r.track == .dial {   // sparkles trailing behind
                for (i, x) in [-0.62, -0.95, -1.2].enumerated() {
                    let sparkle = starLayer(size: r.size * (0.42 - CGFloat(i) * 0.08))
                    sparkle.position = CGPoint(x: r.size * x, y: r.size * (i.isMultiple(of: 2) ? 0.22 : -0.24))
                    if !reduceMotion { sparkle.add(loop("opacity", from: 1, to: 0.1, 0.9, delay: Double(i) * 0.4), forKey: "sparkle") }
                    holder.addSublayer(sparkle)
                }
            }
            holder.addSublayer(starLayer(size: r.size))
        }
    }

    private func place(from oldFraction: Double?) {
        guard let r = rider, bounds.width > 0 else { return }
        holder.isHidden = r.fraction <= 0
        let new = min(1, max(0, r.fraction)), old = oldFraction.map { min(1, max(0, $0)) }

        let keyPath: String, value: (Double) -> CGFloat
        switch r.track {
        case .dial:
            // The dial starts at the lower left and runs clockwise for 270°.
            keyPath = "transform.rotation.z"
            value = { -(135 + 270 * CGFloat($0)) * .pi / 180 }
            pivot.position = CGPoint(x: bounds.midX, y: bounds.midY)
            holder.position = CGPoint(x: min(bounds.width, bounds.height) / 2 - Rider.margin, y: 0)
            holder.setAffineTransform(CGAffineTransform(rotationAngle: -.pi / 2))
        case .bar:
            let width = bounds.width - 2 * Rider.margin
            keyPath = "position.x"
            value = { Rider.margin + max(6, width * CGFloat($0)) }
            pivot.position.y = bounds.midY
        }
        pivot.setValue(value(new), forKeyPath: keyPath)
        if let old, old != new {   // same timing as the dial and bar
            let move = CABasicAnimation(keyPath: keyPath)
            move.fromValue = value(old)
            move.toValue = value(new)
            move.duration = 0.5
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            pivot.add(move, forKey: "move")
        }
    }
}

// MARK: - Scenery: the pond or night sky behind the dashboard

struct Scenery: NSViewRepresentable {
    let decor: Decor
    func makeNSView(context: Context) -> SceneryView { SceneryView() }
    func updateNSView(_ view: SceneryView, context: Context) { view.decor = decor }
}

final class SceneryView: NSView {
    var decor: Decor? { didSet { if decor != oldValue { rebuild() } } }
    private var builtSize = CGSize.zero
    private var random = Seeded(state: 0)

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        layer?.masksToBounds = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func layout() {
        super.layout()
        if !inLiveResize { rebuildIfResized() }
    }
    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        rebuildIfResized()
    }

    private func rebuildIfResized() { if bounds.size != builtSize { rebuild() } }

    private func rebuild() {
        guard let decor, let layer, bounds.width > 0 else { return }
        builtSize = bounds.size
        random = Seeded(state: 7)
        withoutAnimation {
            layer.sublayers = nil
            decor == .koi ? buildPond(in: layer) : buildSky(in: layer)
        }
    }

    private func number(_ range: ClosedRange<CGFloat>) -> CGFloat { .random(in: range, using: &random) }
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: bounds.width * x, y: bounds.height * y) }

    private func gradient(_ colors: [CGColor]) -> CALayer {
        let g = CAGradientLayer()
        g.frame = bounds
        g.colors = colors
        g.startPoint = CGPoint(x: 0.2, y: 1)
        g.endPoint = CGPoint(x: 0.8, y: 0)
        return g
    }

    private func buildPond(in layer: CALayer) {
        layer.addSublayer(gradient([rgb(0x11505A), rgb(0x0A343E), rgb(0x061F27)]))
        for i in 0..<5 {
            let ring = rippleLayer(diameter: number(90...170), delay: Double(i) * 1.7, period: 8)
            ring.position = point(number(0.08...0.92), number(0.08...0.95))
            layer.addSublayer(ring)
        }
        for i in 0..<7 {
            let koi = koiLayer(i, length: number(58...88))
            let path = swimPath()
            koi.position = point(number(0.1...0.9), number(0.1...0.9))
            if !reduceMotion {
                let swim = CAKeyframeAnimation(keyPath: "position")
                swim.path = path
                swim.calculationMode = .paced
                swim.rotationMode = .rotateAuto
                swim.duration = Double(number(48...80))
                swim.timeOffset = Double(number(0...48))
                swim.repeatCount = .infinity
                swim.isRemovedOnCompletion = false
                koi.add(swim, forKey: "swim")
            }
            layer.addSublayer(koi)
        }
        for (x, y, size, flower) in [(0.40, 0.945, 52, true), (0.46, 0.915, 34, false), (0.005, 0.60, 78, false), (1.0, 0.27, 86, true), (0.49, 0.0, 70, false), (0.985, 0.985, 60, false)] as [(CGFloat, CGFloat, CGFloat, Bool)] {
            layer.addSublayer(lilyPad(at: point(x, y), size: size, flower: flower))
        }
    }

    /// A smooth closed loop that wanders around the pond.
    private func swimPath() -> CGPath {
        let center = point(number(0.35...0.65), number(0.35...0.65))
        let spread = CGSize(width: bounds.width * number(0.3...0.5), height: bounds.height * number(0.28...0.5))
        let start = number(0...6.28), direction: CGFloat = number(0...1) < 0.5 ? 1 : -1
        let points = (0..<7).map { i -> CGPoint in
            let angle = start + direction * CGFloat(i) / 7 * 2 * .pi, reach = number(0.7...1.1)
            return CGPoint(x: center.x + cos(angle) * spread.width * reach, y: center.y + sin(angle) * spread.height * reach)
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        let path = CGMutablePath()
        path.move(to: middle(points[6], points[0]))
        for i in 0..<7 { path.addQuadCurve(to: middle(points[i], points[(i + 1) % 7]), control: points[i]) }
        return path
    }

    private func lilyPad(at position: CGPoint, size: CGFloat, flower: Bool) -> CALayer {
        let turn = number(0...6.28)
        let pad = CALayer()
        pad.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        pad.position = position
        pad.contents = drawImage(300, 300) { c in
            let center = CGPoint(x: 150, y: 150)
            c.setFillColor(rgb(0x3E8E5A))
            c.move(to: center)
            c.addArc(center: center, radius: 140, startAngle: turn + 0.22, endAngle: turn - 0.22, clockwise: false)
            c.fillPath()
            c.setStrokeColor(rgb(0x6DBB7C, 0.6))
            c.setLineWidth(4)
            for i in 1..<9 {   // veins
                let angle = turn + CGFloat(i) / 9 * 2 * .pi
                c.move(to: center)
                c.addLine(to: CGPoint(x: 150 + 118 * cos(angle), y: 150 + 118 * sin(angle)))
            }
            c.strokePath()
            guard flower else { return }
            for (count, length, color) in [(8, 92, 0xF7A8C4), (6, 62, 0xFFD3E2)] as [(Int, CGFloat, UInt32)] {
                c.setFillColor(rgb(color))
                for i in 0..<count {
                    c.saveGState()
                    c.translateBy(x: 150, y: 150)
                    c.rotate(by: CGFloat(i) / CGFloat(count) * 2 * .pi)
                    c.fillEllipse(in: CGRect(x: 6, y: -length * 0.2, width: length, height: length * 0.4))
                    c.restoreGState()
                }
            }
            c.setFillColor(rgb(0xFFD166))
            c.fillEllipse(in: CGRect(x: 132, y: 132, width: 36, height: 36))
        }
        if !reduceMotion { pad.add(loop("transform.rotation.z", from: -0.05, to: 0.05, Double(number(4...7))), forKey: "bob") }
        return pad
    }

    private func buildSky(in layer: CALayer) {
        layer.addSublayer(gradient([rgb(0x1D1A4A), rgb(0x0E0F2B), rgb(0x070817)]))
        for (x, y, color) in [(0.2, 0.75, 0x7A4BC8), (0.8, 0.3, 0x2F5FC4)] as [(CGFloat, CGFloat, UInt32)] {   // nebulae
            let cloud = CAGradientLayer()
            cloud.type = .radial
            cloud.colors = [rgb(color, 0.34), rgb(color, 0)]
            cloud.startPoint = CGPoint(x: 0.5, y: 0.5)
            cloud.endPoint = CGPoint(x: 1, y: 1)
            cloud.bounds = CGRect(x: 0, y: 0, width: bounds.width * 0.8, height: bounds.height * 0.9)
            cloud.position = point(x, y)
            layer.addSublayer(cloud)
        }
        for i in 0..<130 {
            let dot = CALayer(), size = number(1...2.8)
            dot.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            dot.cornerRadius = size / 2
            dot.backgroundColor = rgb(i.isMultiple(of: 5) ? 0xFFE3A0 : 0xE4EAFF)
            dot.position = point(number(0...1), number(0...1))
            dot.opacity = Float(number(0.45...1))
            if !reduceMotion && i.isMultiple(of: 4) {
                dot.add(loop("opacity", from: 1, to: 0.15, Double(number(1.2...3.5)), delay: Double(number(0...3))), forKey: "twinkle")
            }
            layer.addSublayer(dot)
        }
        for (x, y, size) in [(0.012, 0.42, 20), (0.988, 0.6, 24), (0.497, 0.2, 18), (0.3, 0.945, 20), (0.6, 0.015, 20)] as [(CGFloat, CGFloat, CGFloat)] {
            let star = starLayer(size: size)
            star.position = point(x, y)
            layer.addSublayer(star)
        }
        layer.addSublayer(moon(at: point(0.44, 0.93)))
        if !reduceMotion { for i in 0..<2 { layer.addSublayer(shootingStar(i)) } }
    }

    private func moon(at position: CGPoint) -> CALayer {
        let moon = CALayer()
        moon.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        moon.position = position
        moon.contents = drawImage(224, 224) { c in
            c.setShadow(offset: .zero, blur: 36, color: rgb(0xFFE9A8, 0.9))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.setFillColor(rgb(0xFFF0C2))
            c.fillEllipse(in: CGRect(x: 52, y: 52, width: 120, height: 120))
            c.setBlendMode(.clear)
            c.fillEllipse(in: CGRect(x: 86, y: 68, width: 112, height: 112))
            c.endTransparencyLayer()
        }
        return moon
    }

    private func shootingStar(_ index: Int) -> CALayer {
        let streak = CAGradientLayer()
        streak.bounds = CGRect(x: 0, y: 0, width: 130, height: 2.5)
        streak.cornerRadius = 1.25
        streak.colors = [rgb(0xFFF3C9, 0), rgb(0xFFF3C9)]
        streak.startPoint = CGPoint(x: 0, y: 0.5)
        streak.endPoint = CGPoint(x: 1, y: 0.5)
        streak.opacity = 0

        let start = index == 0 ? point(0.05, 1.02) : point(0.45, 1.05)
        let end = index == 0 ? point(0.75, 0.45) : point(1.05, 0.55)
        streak.setAffineTransform(CGAffineTransform(rotationAngle: atan2(end.y - start.y, end.x - start.x)))

        // Crosses in about a second, then waits for the rest of its cycle.
        let period = index == 0 ? 9.0 : 14.0, times = [0, 1.1 / period, 1] as [NSNumber]
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = [start, end, end].map { NSValue(point: $0) }
        move.keyTimes = times
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 0, 0]
        fade.keyTimes = times
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = period
        group.timeOffset = period * 0.6
        group.repeatCount = .infinity
        group.isRemovedOnCompletion = false
        streak.add(group, forKey: "fall")
        return streak
    }
}
