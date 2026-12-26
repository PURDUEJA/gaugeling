import SwiftUI

// The coloured part of the dials and bars. These are Core Animation layers, so macOS glides
// them to each new value itself, instead of this app redrawing the window for every frame.

let glideDuration = 0.5

func glide(_ keyPath: String, from: Any, to: Any) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: keyPath)
    a.fromValue = from
    a.toValue = to
    a.duration = glideDuration
    a.timingFunction = CAMediaTimingFunction(name: .easeOut)
    return a
}

/// Three quarters of a circle, starting at the lower left. Needs `Rider.margin` of extra room on every side.
struct Arc: NSViewRepresentable {
    let fraction: Double, color: Color, lineWidth: CGFloat
    var fades = false   // fades in towards the tip, like a comet's tail

    func makeNSView(context: Context) -> ArcView { ArcView() }
    func updateNSView(_ view: ArcView, context: Context) { view.show(self) }
}

final class ArcView: NSView {
    private let gradient = CAGradientLayer(), arc = CAShapeLayer()
    private var shown: Arc?

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        gradient.type = .conic
        gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        arc.fillColor = nil
        arc.strokeColor = .black
        arc.lineCap = .round
        gradient.mask = arc
        // Conic gradients run anticlockwise, so everything is drawn mirrored and flipped back.
        gradient.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        layer?.addSublayer(gradient)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // The gradient starts 12° before the dial does, to cover its rounded end.
    private static func tip(_ fraction: Double) -> [NSNumber] { [0, NSNumber(value: (12 + 270 * fraction) / 360)] }

    func show(_ new: Arc) {
        let old = shown
        shown = new
        let from = min(1, max(0, old?.fraction ?? new.fraction)), to = min(1, max(0, new.fraction))
        withoutAnimation {
            let color = NSColor(new.color).cgColor
            gradient.colors = [new.fades ? color.copy(alpha: color.alpha * 0.2) ?? color : color, color]
            gradient.locations = Self.tip(to)
            gradient.isHidden = new.fraction <= 0
            arc.lineWidth = new.lineWidth
            arc.strokeEnd = max(0.001, to)
            if from != to {
                arc.add(glide("strokeEnd", from: from, to: to), forKey: "glide")
                if new.fades { gradient.add(glide("locations", from: Self.tip(from), to: Self.tip(to)), forKey: "glide") }
            }
        }
    }

    override func layout() {
        super.layout()
        withoutAnimation {
            let side = min(bounds.width, bounds.height)
            gradient.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            gradient.position = CGPoint(x: bounds.midX, y: bounds.midY)
            arc.frame = gradient.bounds
            let start = -45 * CGFloat.pi / 180, before = start - 12 * .pi / 180
            gradient.endPoint = CGPoint(x: 0.5 + 0.5 * cos(before), y: 0.5 + 0.5 * sin(before))
            let path = CGMutablePath()
            path.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: max(0, side / 2 - Rider.margin),
                        startAngle: start, endAngle: start + 1.5 * .pi, clockwise: false)
            arc.path = path
        }
    }
}

struct BarFill: NSViewRepresentable {
    let fraction: Double, color: Color

    func makeNSView(context: Context) -> BarFillView { BarFillView() }
    func updateNSView(_ view: BarFillView, context: Context) { view.show(self) }
}

final class BarFillView: NSView {
    private let fill = CALayer()
    private var shown: BarFill?

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        fill.anchorPoint = .zero
        layer?.addSublayer(fill)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func width(_ fraction: Double) -> CGFloat { max(6, bounds.width * min(1, max(0, fraction))) }

    func show(_ new: BarFill) {
        let old = shown
        shown = new
        withoutAnimation {
            fill.backgroundColor = NSColor(new.color).cgColor
            resize()
            if let old, old.fraction != new.fraction, bounds.width > 0 {
                fill.add(glide("bounds.size.width", from: width(old.fraction), to: width(new.fraction)), forKey: "glide")
            }
        }
    }

    override func layout() {
        super.layout()
        withoutAnimation { resize() }
    }

    private func resize() {
        fill.bounds = CGRect(x: 0, y: 0, width: width(shown?.fraction ?? 0), height: bounds.height)
        fill.cornerRadius = bounds.height / 2
    }
}
