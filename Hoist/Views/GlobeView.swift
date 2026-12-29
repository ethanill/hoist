import SwiftUI
import UIKit

/// Holds the globe: which way it faces, how close it is, and where a flick is taking it.
@MainActor @Observable
final class GlobeHand {
    /// The country that was picked.
    private(set) var chosen: Int?
    /// Nobody has touched it yet, so it turns by itself.
    private(set) var idle = true

    @ObservationIgnored var held = World.Held()
    @ObservationIgnored var time = World.length
    /// While it is on its way here or home, it is not drawn on its own page.
    @ObservationIgnored var flying = false
    @ObservationIgnored var size = CGSize(width: 390, height: 844)
    @ObservationIgnored private var goal: (latitude: Double, longitude: Double, zoom: Double)?
    @ObservationIgnored private var speed = (x: 0.0, y: 0.0)
    @ObservationIgnored private var fingers = false
    /// On the way in to one country, whose flag is raised as in the opening: which, and for how long so far.
    @ObservationIgnored private(set) var rise: (man: Int, clock: Double)?

    /// True while there is something still to move.
    @discardableResult func step(_ dt: Double, still: Bool) -> Bool {
        if !still { time += dt }
        if let rise { climb(rise.man, still ? World.there : rise.clock + dt); return true }
        held.since += dt
        held.focus += ((chosen == nil ? 0 : 1) - held.focus) * (still ? 1 : 1 - exp(-dt * 7))
        if chosen == nil, held.focus < 0.01 { (held.focus, held.star) = (0, nil) }
        var moving = fingers
        if let g = goal {
            let k = still ? 1 : 1 - exp(-dt * 5.2), far = World.Held.wrap(g.longitude - held.longitude)
            held.latitude += (g.latitude - held.latitude) * k
            held.longitude += far * k
            held.zoom += (g.zoom - held.zoom) * k
            if abs(g.latitude - held.latitude) + abs(far) + abs(g.zoom - held.zoom) * 40 < 0.05 { goal = nil }
            moving = true
        } else if !fingers {
            if idle, !still {
                held.longitude -= dt * 5
            }  // it turns west with the sun
            else if abs(speed.x) + abs(speed.y) > 0.05 {
                held.longitude += speed.x * dt
                held.latitude += speed.y * dt
                speed = (speed.x * exp(-dt * 3.2), speed.y * exp(-dt * 3.2))
                moving = true
            }
        }
        held.keep()
        return moving
    }

    /// Raises one country's flag as in the opening, and stays to show where it is. `quick` goes straight there.
    func raise(_ man: Int, quick: Bool) {
        reset()
        idle = false
        rise = (man, quick ? World.there : 0)
    }
    private func climb(_ man: Int, _ clock: Double) {
        rise = (man, clock)
        if clock >= World.whole, chosen == nil { chosen = man }
        guard clock >= World.there, let world = Globe.shared.world else { return }
        rise = nil
        held = .at(world.men[man].home)
        (held.star, held.focus) = (man, 1)
    }
    /// Nobody has to sit through it: a touch goes on to the whole world, and another to the country.
    func hurry() { if let r = rise { rise = (r.man, r.clock < World.whole ? World.whole : World.there) } }

    func touch(_ on: Bool) {
        fingers = on
        if on { (goal, speed) = (nil, (0, 0)); if idle { idle = false } }
    }
    private func degrees(_ x: Double, _ y: Double) -> (Double, Double) {
        let k = World.degrees(held.zoom, size)
        return (-x * k / max(cos(held.latitude * .pi / 180), 0.35), y * k)
    }
    func drag(_ x: Double, _ y: Double) {
        let d = degrees(x, y)
        held.longitude += d.0
        held.latitude += d.1
        held.keep()
    }
    /// Lets go, moving this many points a second.
    func flick(_ x: Double, _ y: Double) {
        let d = degrees(x, y), close = min(held.zoom, 1), small = World.small(held.zoom), sideways = (150 - 110 * close) * small,
            up = (45 - 25 * close) * small
        speed = (Figure.clamp(d.0, -sideways, sideways), Figure.clamp(d.1, -up, up))
    }
    func zoom(_ to: Double) {
        held.zoom = to
        held.keep()
    }

    func choose(_ man: Int?, still: Bool) {
        idle = false
        chosen = man
        guard let man, let world = Globe.shared.world else { return }
        let to = World.Held.at(world.men[man].home, zoom: held.zoom)
        (held.star, held.since) = (man, still ? 9 : -0.15)
        goal = (to.latitude, to.longitude, to.zoom)
        speed = (0, 0)
    }

    /// Turns back to the way it faces in the corner of the index.
    func goHome(_ dt: Double) {
        time += dt
        held.zoom *= exp(-dt * 9)
        held.latitude += (World.home.latitude - held.latitude) * (1 - exp(-dt * 5))
        held.longitude += World.Held.wrap(World.home.longitude - held.longitude) * (1 - exp(-dt * 7))
        held.focus = max(0, held.focus - dt * 4)
    }
    func reset() { (held, chosen, idle, goal, speed, fingers, flying, rise) = (World.Held(), nil, true, nil, (0, 0), false, false, nil) }
}

/// The world, to spin and look at closely. Every figure on it raises its country's flag.
struct GlobeView: View {
    let hand: GlobeHand
    let open: (Country) -> Void
    let leave: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    private var chosen: Country? { hand.chosen.map { Atlas.shared[GlobePlace.all[$0].code] } }

    var body: some View {
        GlobeCanvas(hand: hand, chosen: hand.chosen, still: still)
            .ignoresSafeArea()
            .background(Theme.paper.ignoresSafeArea())
            .overlay(alignment: .bottom) {
                ZStack(alignment: .bottom) {
                    if let chosen {
                        card(chosen).transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    } else if hand.idle {
                        Text("Drag to spin, pinch to zoom, tap a flag")
                            .font(.subheadline)
                            .foregroundStyle(Theme.haze)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 10)
                            .transition(.opacity)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .animation(.snappy(duration: 0.35), value: hand.chosen)
                .animation(.easeOut(duration: 0.25), value: hand.idle)
            }
            .navigationTitle("Globe of flags")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden()
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: leave) { Label("Back", systemImage: "chevron.backward").labelStyle(.iconOnly).fontWeight(.semibold) }
                }
            }
            .accessibilityAction(.escape, leave)
    }

    private func card(_ c: Country) -> some View {
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(c.spokenName).font(.bodoni(25, relativeTo: .title2)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(c.capital).font(.subheadline).foregroundStyle(Theme.haze)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        let button = Button {
            open(c)
        } label: {
            Text("See this flag").padding(.horizontal, 16)
        }.buttonStyle(FilledButton())
        return Group {
            if type.isAccessibilitySize {
                VStack(spacing: 12) {
                    words; button
                }
            } else {
                HStack(spacing: 12) {
                    words; button.fixedSize()
                }
            }
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 14))
        .background(CardPaper())
        .frame(maxWidth: 440)
    }
}

private struct CardPaper: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(scheme == .dark ? Theme.cloud : Theme.paper)
            .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
    }
}

/// The globe itself, its captions, and the touches that move it.
struct GlobeCanvas: UIViewRepresentable {
    let hand: GlobeHand
    let chosen: Int?
    let still: Bool

    func makeUIView(context: Context) -> Canvas { Canvas(hand) }
    func updateUIView(_ v: Canvas, context: Context) {
        v.stage.still = still
        v.wake()
    }

    final class Canvas: UIView, UIGestureRecognizerDelegate {
        let stage = WorldStage()
        private let captions = Captions(), hand: GlobeHand
        /// So that the clock can be read whatever is behind it.
        private let clear = CAGradientLayer()
        private var zoomed = 0.0, before = CGPoint.zero

        init(_ hand: GlobeHand) {
            self.hand = hand
            super.init(frame: .zero)
            stage.isUserInteractionEnabled = false
            addSubview(stage)
            addSubview(captions)
            layer.addSublayer(clear)
            shade()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: Canvas, _) in v.shade() }
            stage.picture = { [weak self] in self?.step($0) }
            let pan = UIPanGestureRecognizer(target: self, action: #selector(pan)),
                pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch)),
                tap = UITapGestureRecognizer(target: self, action: #selector(tap))
            pan.maximumNumberOfTouches = 2
            pan.allowedScrollTypesMask = .continuous
            for g in [pan, pinch, tap] { g.delegate = self; addGestureRecognizer(g) }
            isAccessibilityElement = true
            accessibilityLabel = "Globe of flags"
            accessibilityHint = "Swipe up or down to go from flag to flag."
            accessibilityTraits = .adjustable
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            for v in [stage, captions] { v.frame = bounds }
            if bounds.width > 1 { hand.size = bounds.size }
            let bar = window?.safeAreaInsets.top ?? 0
            clear.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bar > 0 ? bar + 10 : 0)
            wake()
        }
        private func shade() {
            let paper = UIColor(Theme.paper).resolvedColor(with: traitCollection)
            clear.colors = [0.9, 0.8, 0].map { paper.withAlphaComponent($0).cgColor }
            clear.locations = [0, 0.6, 1]
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            Task {
                // If it is not there yet it fades in. Coming from the corner of the index it always is.
                let waits = !Globe.shared.isReady(dark: stage.dark)
                if waits { stage.alpha = 0 }
                guard await Globe.shared.ready(dark: stage.dark) else { return }
                stage.start()
                if waits { UIView.animate(withDuration: 0.3) { self.stage.alpha = 1 } }
            }
        }

        /// With Reduce Motion on nothing stirs by itself, so there is nothing to draw until something changes.
        func wake() { if stage.still { stage.setNeedsDisplay() } }

        private func step(_ dt: Double) -> World.View? {
            guard !hand.flying, let world = Globe.shared.world else { return nil }
            if hand.step(stage.still ? 1.0 / 60 : dt, still: stage.still), stage.still { DispatchQueue.main.async { self.wake() } }
            let size = bounds.size, scale = stage.contentScaleFactor
            if let r = hand.rise {
                return world.raising(
                    r.man, r.clock, to: .at(world.men[r.man].home), time: hand.time, size: size, scale: scale, dark: stage.dark)
            }
            let v = world.held(hand.held, time: hand.time, size: size, scale: scale, dark: stage.dark, dock: .zero)
            // The captions go by where everything was in the last picture, which is close enough.
            captions.show(world, zoom: hand.held.zoom, star: hand.held.star, dark: stage.dark)
            return v
        }

        // MARK: Touch

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
            a.view === self && b.view === self
        }

        /// On the way in to a country, a touch only hurries it along.
        private func hurried(_ g: UIGestureRecognizer) -> Bool {
            guard hand.rise != nil else { return false }
            hand.hurry()
            if !(g is UITapGestureRecognizer) { g.isEnabled = false; g.isEnabled = true }
            return true
        }
        @objc private func pan(_ g: UIPanGestureRecognizer) {
            if hurried(g) { return }
            let p = g.translation(in: self)
            switch g.state {
            case .began: hand.touch(true); before = p
            case .changed: hand.drag(p.x - before.x, p.y - before.y); before = p
            case .ended:
                hand.touch(false)
                let v = g.velocity(in: self)
                if !stage.still, hypot(v.x, v.y) > 40 { hand.flick(v.x, v.y) }
            default: hand.touch(false)
            }
            wake()
        }
        @objc private func pinch(_ g: UIPinchGestureRecognizer) {
            if hurried(g) { return }
            if g.state == .began { hand.touch(true); zoomed = hand.held.zoom }
            if g.state == .changed { hand.zoom(zoomed + World.pinch(max(g.scale, 0.01), bounds.size)) }
            if g.state == .ended || g.state == .cancelled { hand.touch(false) }
            wake()
        }
        @objc private func tap(_ g: UITapGestureRecognizer) {
            guard !hurried(g), let world = Globe.shared.world else { return }
            let man = world.find(g.location(in: self), in: bounds.size, slack: 24)
            hand.choose(man == hand.chosen ? nil : man, still: stage.still)
        }

        // MARK: VoiceOver

        override var accessibilityValue: String? {
            get { hand.chosen.map { Atlas.shared[GlobePlace.all[$0].code].spokenName } ?? "No flag chosen" }
            set {}
        }
        override func accessibilityIncrement() { go(1) }
        override func accessibilityDecrement() { go(-1) }
        /// From one flag to the next, in the order of the index.
        private func go(_ by: Int) {
            let all = Atlas.shared.countries, now = hand.chosen.flatMap { c in all.firstIndex { $0.code == GlobePlace.all[c].code } }
            let next = all[((now ?? (by > 0 ? -1 : 0)) + by + all.count) % all.count]
            hand.choose(GlobePlace.all.firstIndex { $0.code == next.code }, still: stage.still)
        }
    }
}

/// Names under the figures, once you are close enough to want them.
private final class Captions: UIView {
    private var layers: [Int: CALayer] = [:]
    private var drawn: [Int: UIImage] = [:], dark = false

    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false; isAccessibilityElement = false }
    required init?(coder: NSCoder) { fatalError() }

    private static let font = UIFont.systemFont(
        ofSize: min(UIFontMetrics(forTextStyle: .caption2).scaledValue(for: 11.5), 16), weight: .medium)

    /// Dark on a rim of paper, so that it can be read over anything.
    private func image(_ man: Int) -> UIImage {
        if let i = drawn[man] { return i }
        var lines = [""]
        for word in Atlas.shared[GlobePlace.all[man].code].spokenName.split(separator: " ") {
            if !lines.last!.isEmpty, lines.last!.count + 1 + word.count > 15 {
                lines.append(String(word))
            } else {
                lines[lines.count - 1] += (lines.last!.isEmpty ? "" : " ") + word
            }
        }
        let style = NSMutableParagraphStyle(), traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        style.alignment = .center
        let ink = UIColor(Theme.ink).resolvedColor(with: traits), paper = UIColor(Theme.paper).resolvedColor(with: traits)
        let text = lines.joined(separator: "\n") as NSString,
            plain: [NSAttributedString.Key: Any] = [.font: Self.font, .paragraphStyle: style, .foregroundColor: ink]
        let
            size = text.boundingRect(
                with: CGSize(width: 300, height: 200), options: .usesLineFragmentOrigin, attributes: plain, context: nil
            ).size, box = CGRect(x: 0, y: 0, width: ceil(size.width) + 6, height: ceil(size.height) + 6)
        let i = UIGraphicsImageRenderer(size: box.size).image { c in
            c.cgContext.setLineJoin(.round)
            let inside = box.insetBy(dx: 3, dy: 3)
            text.draw(
                with: inside, options: .usesLineFragmentOrigin, attributes: plain.merging([.strokeColor: paper, .strokeWidth: 30]) { $1 },
                context: nil)
            text.draw(with: inside, options: .usesLineFragmentOrigin, attributes: plain, context: nil)
        }
        drawn[man] = i
        return i
    }

    func show(_ world: World, zoom: Double, star: Int?, dark: Bool) {
        if dark != self.dark { self.dark = dark; drawn = [:]; layers.values.forEach { $0.removeFromSuperlayer() }; layers = [:] }
        let near =
            (bounds.width < bounds.height ? Figure.smooth(0.66, 0.86, zoom) : Figure.smooth(0.84, 0.97, zoom)) * (star == nil ? 1 : 0.35)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var seen = Set<Int>()
        if near > 0 {
            for h in world.hits where h.man != star {
                // Where a figure has had to be small to fit, there is no room for a name either.
                let k = near * Figure.smooth(0.72, 0.84, h.facing) * Figure.smooth(0.6, 0.8, h.fits)
                if k <= 0 { continue }
                let l =
                    layers[h.man]
                    ?? {
                        let l = CALayer(), i = image(h.man)
                        (l.contents, l.contentsScale, l.bounds, l.anchorPoint) = (
                            i.cgImage, i.scale, CGRect(origin: .zero, size: i.size), CGPoint(x: 0.5, y: 0)
                        )
                        layer.addSublayer(l)
                        layers[h.man] = l
                        return l
                    }()
                l.position = world.place(h.foot, in: bounds.size)
                l.opacity = Float(k)
                seen.insert(h.man)
            }
        }
        for (man, l) in layers where !seen.contains(man) { l.removeFromSuperlayer(); layers[man] = nil }
        CATransaction.commit()
    }
}

/// The little globe in the corner of the index, just as the opening leaves it.
struct GlobeOrb: UIViewRepresentable {
    func makeUIView(context: Context) -> Face { Face() }
    func updateUIView(_ v: Face, context: Context) {}
    func sizeThatFits(_ p: ProposedViewSize, uiView: Face, context: Context) -> CGSize? { CGSize(width: 44, height: 44) }

    final class Face: UIImageView {
        /// The one on the page, so that the globe knows where to fly.
        static weak var current: Face?

        init() {
            super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
            contentMode = .scaleAspectFit
            isUserInteractionEnabled = false
            dress()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: Face, _) in v.dress() }
        }
        required init?(coder: NSCoder) { fatalError() }

        private func dress() { image = .bundled(traitCollection.userInterfaceStyle == .dark ? "globe/small-dark" : "globe/small") }
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { Self.current = self } }
        override var intrinsicContentSize: CGSize { CGSize(width: 44, height: 44) }
    }
}
