import SwiftUI
import UIKit

/// The world on its way: out of the opening, out of the corner of the index to fill the page, and back again.
/// It goes over the pages, and the brush changes them underneath.
@MainActor
enum Flight {
    private static var window: UIWindow?, waiting = false

    /// From the corner of the index out to a page of its own.
    static func out(_ hand: GlobeHand, to page: @escaping () -> Void) {
        guard !waiting else { return }
        hand.reset() // it may have been left for a flag, facing anywhere
        let dark = key?.traitCollection.userInterfaceStyle == .dark
        if Globe.shared.isReady(dark: dark) || UIAccessibility.isReduceMotionEnabled { return fly(.out, hand, page) }
        // It has to be read first. That is usually quick, and if it is not, its own page is the better place to wait.
        waiting = true
        let go = { if waiting { waiting = false; fly(.out, hand, page) } }
        Task { _ = await Globe.shared.ready(dark: dark); go() }
        Task { try? await Task.sleep(for: .seconds(0.5)); go() }
    }
    /// And home again.
    static func home(_ hand: GlobeHand, to page: @escaping () -> Void) { fly(.home, hand, page) }

    private static func fly(_ way: FlightView.Way, _ hand: GlobeHand, _ page: @escaping () -> Void) {
        var plain = Transaction()
        plain.disablesAnimations = true
        guard !UIAccessibility.isReduceMotionEnabled, window == nil, let old = GlobeOrb.Face.current?.window ?? key, let scene = old.windowScene,
              Globe.shared.isReady(dark: old.traitCollection.userInterfaceStyle == .dark), let picture = way == .out ? old.snapshotView(afterScreenUpdates: false) : UIView() else {
            if way == .home { hand.reset() }
            return withTransaction(plain, page)
        }
        let over = UIWindow(windowScene: scene)
        over.windowLevel = .normal + 1
        over.backgroundColor = .clear
        over.isUserInteractionEnabled = false
        over.accessibilityElementsHidden = true
        let host = UIViewController()
        over.rootViewController = host
        window = over
        let sheet = FlightView(way, hand: hand, picture: way == .out ? picture : nil) {
            over.isHidden = true
            if window === over { window = nil }
        }
        sheet.floor = old.tabBarTop
        sheet.frame = old.bounds
        sheet.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        host.view.addSubview(sheet)
        over.isHidden = false
        withTransaction(plain, page)
    }

    private static var key: UIWindow? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first }
}

/// Paper, the world on it, and at the opening the name of the app.
final class FlightView: UIView {
    enum Way: Equatable {
        /// `brief` for someone who has seen it before.
        case opening(brief: Bool)
        case out, home
    }

    private let way: Way, hand: GlobeHand?, done: () -> Void
    private let paper = UIView(), stage = WorldStage(), word = Wordmark(), picture: UIView?
    private var clock = 0.0, landed = false, over = false
    /// Where the tab bar begins, which stays as it is.
    var floor: CGFloat?

    init(_ way: Way, hand: GlobeHand? = nil, picture: UIView? = nil, done: @escaping () -> Void) {
        (self.way, self.hand, self.picture, self.done) = (way, hand, picture, done)
        super.init(frame: .zero)
        paper.backgroundColor = UIColor(Theme.paper)
        addSubview(paper)
        if let picture { addSubview(picture) }
        addSubview(stage)
        stage.isUserInteractionEnabled = false
        stage.picture = { [weak self] in self?.step($0) }
        hand?.flying = true
        if case .opening(let brief) = way {
            addSubview(word)
            clock = brief ? World.brief : 0
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(skip)))
        } else {
            GlobeOrb.Face.current?.alpha = 0
            stage.start()
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        for v in [paper, stage, word] { v.frame = bounds }
        // What the brush uncovers: the old page as the world comes out, and the paper as it goes home.
        if let sheet = way == .out ? picture : paper, sheet.layer.mask?.bounds.size != bounds.size {
            let edge = BristleEdge(height: bounds.height, width: bounds.width)
            if way == .out { edge.transform = CATransform3DMakeScale(-1, 1, 1) }
            sheet.layer.mask = edge
            sweep(swept)
        }
        if let floor {
            let fade = CAGradientLayer()
            fade.frame = bounds
            fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
            fade.locations = [0, NSNumber(value: Double(floor / bounds.height)), NSNumber(value: Double((floor + 8) / bounds.height))]
            layer.mask = fade
        }
    }

    private var swept = 0.0
    private func sweep(_ k: Double) {
        swept = k
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ((way == .out ? picture : paper)?.layer.mask as? BristleEdge)?.edge = k
        CATransaction.commit()
    }

    /// The little globe comes back just before this one has quite landed on it, so that there is only ever one.
    private func land() {
        guard !landed else { return }
        landed = true
        UIView.animate(withDuration: 0.15) { GlobeOrb.Face.current?.alpha = 1 }
    }
    private func finish() {
        guard !over else { return }
        over = true
        land()
        stage.isPaused = true
        done()
    }

    /// Where the little globe is, on this view.
    private var dock: CGRect {
        guard let face = GlobeOrb.Face.current, let from = face.window, face.bounds.width > 1 else { return CGRect(x: bounds.width - 60, y: safeAreaInsets.top, width: 44, height: 44) }
        return convert(from.convert(face.convert(face.bounds, to: nil), to: window), from: window)
    }

    private func step(_ dt: Double) -> World.View? {
        guard !over, let world = Globe.shared.world else { return nil }
        let size = bounds.size, dark = stage.dark, scale = stage.contentScaleFactor
        switch way {
        case .opening:
            clock += dt
            if clock >= World.length { finish(); return nil }
            if clock > World.length - 0.15 { land() }
            word.show(clock, size)
            sweep(pow(Figure.smooth(World.leaves + 0.10, World.leaves + 0.85, clock), 1.3))
            return world.opening(clock, size: size, scale: scale, dark: dark, dock: dock)
        case .out, .home:
            guard let hand else { return nil }
            clock += dt / (way == .out ? 0.95 : 0.85)
            if way == .out {
                sweep(1 - Figure.smooth(0.12, 1, 1 - clock))
                hand.time += dt
                hand.held.leave = Figure.smooth(0, 1, 1 - clock)
                // Its own page takes over, and is given a moment to draw the same picture before this one goes.
                if clock > 1 { hand.held.leave = 0; hand.flying = false }
                if clock > 1.12 { finish() }
            } else {
                hand.goHome(dt)
                hand.held.leave = Figure.smooth(0, 1, clock)
                sweep(Figure.smooth(0.12, 1, clock))
                if clock > 0.84 { land() }
                if clock >= 1 { hand.reset(); finish(); return nil }
            }
            return world.held(hand.held, time: hand.time, size: size, scale: scale, dark: dark, dock: dock)
        }
    }

    @objc private func skip() { clock = max(clock, World.leaves) }

    /// Starts the opening once it can be drawn. If that takes too long there is none this time.
    func open() {
        guard case .opening(let brief) = way else { return }
        Task {
            let patience = Task { try? await Task.sleep(for: .seconds(brief ? 1.6 : 4)); if !Task.isCancelled, stage.isPaused { fade() } }
            let ready = await Globe.shared.ready(dark: stage.dark)
            patience.cancel()
            guard ready, !over, alpha == 1 else { return fade() }
            UserDefaults.standard.set(true, forKey: "opened")
            if UIAccessibility.isReduceMotionEnabled { // one still picture
                clock = 5.6
                word.show(clock, bounds.size)
                stage.picture = { [weak self] _ in self.flatMap { Globe.shared.world?.opening($0.clock, size: $0.bounds.size, scale: $0.stage.contentScaleFactor, dark: $0.stage.dark, dock: $0.dock) } }
                stage.still = true
                stage.start()
                try? await Task.sleep(for: .seconds(1.4))
                return fade()
            }
            GlobeOrb.Face.current?.alpha = 0
            stage.start()
        }
    }
    private func fade() {
        guard !over else { return }
        UIView.animate(withDuration: 0.3) { self.alpha = 0 } completion: { _ in self.finish() }
    }
}

/// The name, each letter drawn up from the rule it stands on.
private final class Wordmark: UIView {
    private let letters = "Hoist".map { c in
        let l = UILabel()
        l.text = String(c)
        l.textColor = UIColor(Theme.ink)
        l.layer.mask = CALayer()
        l.layer.mask?.backgroundColor = UIColor.black.cgColor
        return l
    }
    private var laid = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        letters.forEach { $0.alpha = 0; addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func lay(_ size: CGSize) {
        laid = size
        let page = World.Opening(size), try_ = UIFont(name: "BodoniSvtyTwoITCTT-Book", size: 100) ?? .systemFont(ofSize: 100)
        let wide = ("Hoist" as NSString).size(withAttributes: [.font: try_]).width, font = try_.withSize(100 * page.word / wide)
        for (i, l) in letters.enumerated() {
            // Measured as a word, so that the letters keep their proper distances.
            let to = (String("Hoist".prefix(i + 1)) as NSString).size(withAttributes: [.font: font]).width, own = (l.text! as NSString).size(withAttributes: [.font: font]).width
            l.font = font
            l.frame = CGRect(x: page.base.x - page.word / 2 + to - own, y: page.base.y - font.ascender, width: ceil(own), height: font.lineHeight)
        }
    }

    func show(_ t: Double, _ size: CGSize) {
        if laid != size { lay(size) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let off = Figure.smooth(World.leaves - 0.25, World.leaves + 0.12, t)
        for (i, l) in letters.enumerated() {
            let from = World.letters + Double(i) * 0.09, up = Figure.smooth(from, from + 0.48, t), all = l.bounds
            l.alpha = Figure.smooth(from, from + 0.5, t) * (1 - off)
            l.layer.mask?.frame = CGRect(x: -all.width * 0.2, y: all.height * (1 - up), width: all.width * 1.4, height: all.height * up)
        }
        CATransaction.commit()
    }
}

/// The opening, over everything. It plays in full once, and briefly on later launches.
struct Opening: UIViewRepresentable {
    let done: () -> Void

    /// Whether to play it now. Not over a page someone asked for, nor for VoiceOver, which it would only keep waiting.
    /// Launch with "-opening full", "-opening brief" or "-opening none" to choose.
    static var due: Bool {
        let asked = UserDefaults.standard.string(forKey: "opening")
        if asked == "none" || NSClassFromString("XCTestCase") != nil || UIAccessibility.isVoiceOverRunning { return false }
        return asked != nil || !(seen && UIAccessibility.isReduceMotionEnabled)
    }
    private static var seen: Bool { UserDefaults.standard.string(forKey: "opening").map { $0 == "brief" } ?? UserDefaults.standard.bool(forKey: "opened") }

    func makeUIView(context: Context) -> FlightView {
        let v = FlightView(.opening(brief: Self.seen), done: done)
        v.open()
        return v
    }
    func updateUIView(_ v: FlightView, context: Context) {}
}
