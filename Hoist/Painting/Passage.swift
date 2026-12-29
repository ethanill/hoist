import SwiftUI
import UIKit

/// Goes to another page by painting it, or by biting. A brush crosses the old page leaving a flag on clean paper,
/// and the wind takes the flag off again to show the new page. Moves forward are painted,
/// and so is leaving the passport. Going back is immediate everywhere else, and nothing here ever gets in the way of a touch.
@MainActor
enum Passage {
    private(set) static var window: UIWindow?
    private static var ended = Date.distantPast
    private(set) static var last: Cloth?
    /// When the page being turned to can be seen in full. A game's clock waits for this.
    private(set) static var clears = Date.distantPast

    enum Flag {
        /// Any flag will do.
        case any
        case only(Cloth)
        /// The new page paints a flag of its own, so the brush only uncovers it.
        case pageOwn
    }

    /// `keepsTabs`: both pages have the tab bar, so the brush stops above it and it stays usable.
    static func turn(_ flag: Flag = .any, keepsTabs: Bool = false, to page: @escaping () -> Void) {
        // Someone moving about quickly should not have to wait for a flag each time.
        let hurried = window != nil || Date.now.timeIntervalSince(ended) < 0.6
        guard !UIAccessibility.isReduceMotionEnabled, !hurried, let scene = activeScene, let old = scene.keyWindow,
              let picture = old.snapshotView(afterScreenUpdates: false) else { return page() }

        let cloth: Cloth? = switch flag {
        case .any: .any(besides: last)
        case .only(let c): c
        case .pageOwn: nil
        }
        last = cloth ?? last
        clears = .now + PassageView.length(cloth != nil)
        let over = UIWindow(windowScene: scene)
        over.windowLevel = .normal + 1
        over.backgroundColor = .clear
        over.isUserInteractionEnabled = false
        over.accessibilityElementsHidden = true
        let host = UIViewController()
        over.rootViewController = host
        window = over

        // A sheet covers the tab bar, so there the brush goes all the way down.
        let bar = keepsTabs && old.rootViewController?.presentedViewController == nil ? old.tabBarTop : nil
        let sheet = PassageView(picture: picture, cloth: cloth, floor: bar, dark: old.traitCollection.userInterfaceStyle == .dark) {
            over.isHidden = true
            guard window === over else { return }
            window = nil
            ended = .now
        }
        sheet.frame = old.bounds
        sheet.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        host.view.addSubview(sheet)
        over.isHidden = false

        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain, page)
    }

    /// The way into The Gauntlet. The beast on the old page opens wide, fangs shut over everything from above and below, and they part on the new page.
    static func bite(to page: @escaping () -> Void) {
        guard !UIAccessibility.isReduceMotionEnabled, window == nil, let scene = activeScene, let old = scene.keyWindow else { return page() }
        clears = .now + BiteView.length
        let over = UIWindow(windowScene: scene)
        over.windowLevel = .normal + 1
        over.backgroundColor = .clear
        over.accessibilityElementsHidden = true
        let host = UIViewController(), view = BiteView(frame: old.bounds)
        over.rootViewController = host
        host.view.backgroundColor = .clear
        host.view.addSubview(view)
        window = over
        over.isHidden = false
        view.run {
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain, page)
        } parting: {
            over.isUserInteractionEnabled = false
        } done: {
            over.isHidden = true
            guard window === over else { return }
            window = nil
            ended = .now
        }
    }

    private static var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

extension UIView {
    /// Where the tab bar begins, if there is one along the bottom.
    var tabBarTop: CGFloat? {
        if let bar = self as? UITabBar, !bar.isHidden, let window {
            let f = bar.convert(bar.bounds, to: window)
            return f.minY > window.bounds.height * 0.7 && f.minY < window.bounds.height ? f.minY : nil
        }
        for v in subviews { if let y = v.tabBarTop { return y } }
        return nil
    }
}

/// The old page, then paper, then the new page showing through, with the flag over the joins.
private final class PassageView: UIView {
    private let old = UIView(), paper = UIView(), stage = FlagStage()
    private let done: () -> Void
    private let cloth: Cloth?
    private var link: CADisplayLink?
    private var clock = 0.0, before: CFTimeInterval?
    private static let sweep = 0.5, hold = 0.42

    static func length(_ painted: Bool) -> Double { painted ? hold + 0.54 : sweep }

    init(picture: UIView, cloth: Cloth?, floor: CGFloat?, dark: Bool, done: @escaping () -> Void) {
        self.cloth = cloth
        self.done = done
        super.init(frame: picture.bounds)
        paper.backgroundColor = UIColor(Theme.paper)
        paper.isHidden = cloth == nil
        old.addSubview(picture)
        for v in [paper, old] {
            v.frame = bounds
            addSubview(v)
            v.layer.mask = BristleEdge(height: bounds.height, width: bounds.width)
        }
        stage.frame = bounds
        stage.dark = dark
        stage.brushTime = Self.sweep * 1.3
        stage.blowTime = 0.5
        stage.hang = { v, aspect in
            let w = min(v.width * 1.02, 760), h = w / aspect
            return CGRect(x: v.width / 2 - w * 0.6, y: v.height * 0.44 - h / 2, width: w, height: h)
        }
        addSubview(stage)
        if let floor {
            let fade = CAGradientLayer()
            fade.frame = bounds
            fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
            fade.locations = [0, NSNumber(value: Double(floor / bounds.height)), NSNumber(value: Double((floor + 8) / bounds.height))]
            layer.mask = fade
        }
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        stage.show(cloth)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tick(_ l: CADisplayLink) {
        clock += min(l.timestamp - (before ?? l.timestamp), 1.0 / 30)
        before = l.timestamp
        func ease(_ x: Double) -> CGFloat { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        (old.layer.mask as? BristleEdge)?.edge = ease(clock / Self.sweep)
        // The wind gathers speed, so the paper goes faster and faster.
        (paper.layer.mask as? BristleEdge)?.edge = pow(min(max((clock - Self.hold - 0.06) / 0.44, 0), 1), 1.5)
        CATransaction.commit()
        if clock > Self.hold, stage.isPaused == false { stage.show(nil) }
        if clock > Self.length(cloth != nil) {
            link?.invalidate()
            link = nil
            done()
        }
    }
}

/// Two walls of fangs that meet in the middle.
private final class BiteView: UIView {
    private let throat = UIView(), walls = [UIView(), UIView()]
    private static let gape = 0.26, snap = 0.19, held = 0.45, part = 0.52
    /// How long it is before the new page can be seen.
    static let length = gape + snap + held + part * 0.6

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Big fangs for a big screen.
        let w = frame.width + 20, big = min(max(min(frame.height / 620, max(1, frame.width / 500)), 0.6), 1.7)
        let fangs = 151 * big, tall = frame.height / 2 + 63 * big
        throat.backgroundColor = UIColor(red: 0.02, green: 0.027, blue: 0.043, alpha: 1)
        throat.frame = bounds.insetBy(dx: -20, dy: -20)
        throat.alpha = 0
        addSubview(throat)
        for (i, wall) in walls.enumerated() {
            wall.frame = CGRect(x: -10, y: i == 0 ? 0 : frame.height - tall, width: w, height: tall)
            let hide = UIImageView(image: Self.fur(CGSize(width: w, height: tall - fangs + 1), big, below: i == 1)), teeth = UIImageView(image: Self.teeth(CGSize(width: w, height: fangs), big, below: i == 1))
            hide.frame.origin.y = i == 0 ? 0 : fangs - 1
            teeth.frame.origin.y = i == 0 ? tall - fangs : 0
            wall.addSubview(hide)
            wall.addSubview(teeth)
            wall.transform = away(i)
            addSubview(wall)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func away(_ i: Int) -> CGAffineTransform { CGAffineTransform(translationX: 0, y: walls[i].bounds.height * (i == 0 ? -1.01 : 1.01)) }

    func run(shut: @escaping () -> Void, parting: @escaping () -> Void, done: @escaping () -> Void) {
        let thud = UIImpactFeedbackGenerator(style: .heavy)
        thud.prepare()
        UIView.animate(withDuration: 0.15, delay: Self.gape + 0.06) { self.throat.alpha = 1 }
        let close = UIViewPropertyAnimator(duration: Self.snap, controlPoint1: CGPoint(x: 0.6, y: 0), controlPoint2: CGPoint(x: 1, y: 0.7)) { self.walls.forEach { $0.transform = .identity } }
        close.addCompletion { [self] _ in
            throat.alpha = 1
            thud.impactOccurred()
            let shake = CAKeyframeAnimation(keyPath: "transform.translation")
            shake.values = [(0, 0), (0, 9), (-5, -7), (4, 5), (-2, -2), (0, 0)].map { CGSize(width: $0.0, height: $0.1) }
            shake.duration = 0.24
            layer.add(shake, forKey: "shake")
            shut()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.held) { [self] in
                parting()
                UIView.animate(withDuration: 0.16) { self.throat.alpha = 0 }
                let open = UIViewPropertyAnimator(duration: Self.part, controlPoint1: CGPoint(x: 0.5, y: 0), controlPoint2: CGPoint(x: 0.15, y: 1)) { self.walls.indices.forEach { self.walls[$0].transform = self.away($0) } }
                open.addCompletion { _ in done() }
                open.startAnimation()
            }
        }
        close.startAnimation(afterDelay: Self.gape)
    }

    private static let gum = UIColor(red: 0.012, green: 0.024, blue: 0.04, alpha: 1)

    /// The hide that the fangs grow from, darker towards them.
    private static func fur(_ size: CGSize, _ big: CGFloat, below: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { r in
            Beast.part("fur", 3 / big).drawAsPattern(in: CGRect(origin: .zero, size: size))
            shade(r.cgContext, [(0, 0), (1, 0.94)], from: below ? 42 * big : size.height - 42 * big, to: below ? 0 : size.height)
        }
    }

    /// A row of fangs, with the dark gum at their roots.
    private static func teeth(_ size: CGSize, _ big: CGFloat, below: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { r in
            let tile = Beast.part(below ? "wall-low" : "wall-top"), w = 234 * big
            for x in stride(from: -20.0, to: size.width, by: w) { tile.draw(in: CGRect(x: x, y: 0, width: w, height: size.height)) }
            r.cgContext.setBlendMode(.sourceAtop)
            let root = 92 * big
            shade(r.cgContext, [(0, 1), (0.06, 1), (0.14, 0.75), (0.48, 0), (1, 0)], from: below ? size.height : 0, to: below ? size.height - root : root)
        }
    }

    private static func shade(_ c: CGContext, _ stops: [(at: CGFloat, alpha: CGFloat)], from: CGFloat, to: CGFloat) {
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { gum.withAlphaComponent($0.alpha).cgColor } as CFArray, locations: stops.map(\.at)) else { return }
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
    }
}

/// A mask that hides everything the brush has passed, with the soft, uneven edge of a drying brush.
final class BristleEdge: CALayer {
    private let rough = CALayer(), solid = CALayer()
    private let across: CGFloat
    private static let reach: CGFloat = 190

    init(height: CGFloat, width: CGFloat) {
        across = width
        super.init()
        frame = CGRect(x: 0, y: 0, width: width, height: height)
        rough.contents = Self.picture
        rough.frame = CGRect(x: 0, y: 0, width: Self.reach, height: height)
        solid.backgroundColor = UIColor.black.cgColor
        addSublayer(rough)
        addSublayer(solid)
        edge = 0
    }

    override init(layer: Any) { across = 0; super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// 0 hides nothing, 1 hides everything.
    var edge: CGFloat = 0 {
        didSet {
            let x = -Self.reach + (across + Self.reach) * edge
            rough.frame.origin.x = x
            solid.frame = CGRect(x: x + Self.reach, y: 0, width: max(0, across - x - Self.reach), height: bounds.height)
        }
    }

    private static let picture: CGImage? = {
        let w = 190, h = 520
        var rng = Seeded(5)
        var px = [UInt8](repeating: 0, count: w * h * 4)
        var knots = (0..<40).map { _ in Double.random(in: 0...1, using: &rng) }
        knots.append(knots[0])
        for y in 0..<h {
            let k = Double(y) / Double(h) * 39, i = Int(k), t = k - Double(i)
            let lag = (knots[i] * (1 - t) + knots[i + 1] * t) * 80 + Double.random(in: 0...22, using: &rng)
            for x in 0..<w {
                let a = min(max((Double(x) - lag) / 88, 0), 1)
                px[(y * w + x) * 4 + 3] = UInt8(a * a * (3 - 2 * a) * 255)
            }
        }
        return px.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }()
}
