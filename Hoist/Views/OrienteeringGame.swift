import SwiftUI

/// The flag in hand. Only what shows it has to follow every move.
@Observable private final class Hand {
    var code: String?
    /// The foot of the pole, which is what points.
    var foot = CGPoint.zero
    var over: String?
    /// It has clicked into the holster that it is over.
    var slotted = false
}

/// Keeps the layout of the map until the space for it changes.
private final class Fitted {
    private var last: LaidChart?

    func chart(_ map: RegionMap, _ codes: [String], in size: CGSize, type: CGFloat) -> LaidChart {
        if let last, last.codes == codes, last.size == size, last.type == type * last.fit.u { return last }
        let new = LaidChart(map, codes, in: size, type: type, outlines: last?.codes == codes ? last?.outlines : nil)
        last = new
        return new
    }
}

/// A map of neighbouring countries and ten of their flags. Drag each flag to where it belongs, against the clock.
struct OrienteeringGame: View {
    let region: Region
    /// Leaves the game for the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State private var round: FlaggleRound
    @State private var play: Play
    @State private var hand = Hand()
    @State private var fitted = Fitted()
    /// Chosen with a tap, to be planted with another.
    @State private var held: String?
    @State private var shaking: String?
    @State private var note = ""
    @State private var asking = false
    /// The last flag was let go in its holster.
    @State private var slotted = false
    /// Where the map and the flags in the tray are on the screen.
    @State private var ground = CGRect.zero
    @State private var tray: [String: CGRect] = [:]

    @ScaledMetric(relativeTo: .headline) private var type: CGFloat = 15.5

    private let map: RegionMap

    /// `relay` is for a round of The Gauntlet.
    init(region: Region, relay: Relay? = nil, browse: @escaping () -> Void) {
        self.region = region
        self.browse = browse
        map = region.map
        _round = State(initialValue: FlaggleRound(region, limit: relay?.left))
        _play = State(initialValue: Play(relay))
    }

    var body: some View {
        Group {
            if let ending = play.ending {
                RoundResult(
                    round: round, ending: ending, on: region,
                    words: .init(done: "planted", said: "You tried", fastest: "Your fastest on this map yet."),
                    browse: browse, again: restart, done: quit
                )
            } else {
                game.id(play.began).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .background(Theme.paper.ignoresSafeArea())
        .warnsBeforeLeaving($asking, restart: restart, leave: quit)
        .whenLate(play.deadline(after: round.mistakes)) {
            round.runOut()
            (held, note) = (nil, "Time's up.")
            play.lose(round)
        }
    }

    private func quit() { Passage.turn { dismiss() } }

    /// Once a round is over, there is nothing left to lose.
    private func leave() {
        if let relay = play.relay { relay.leave() } else if round.isOver || round.isLost { quit() } else { asking = true }
    }

    private var game: some View {
        GeometryReader { geo in
            // With room to the side, the flags go there.
            let aside = geo.size.width >= 900 || geo.size.width >= 640 && geo.size.width > geo.size.height, low = geo.size.height < 480
            VStack(spacing: 0) {
                header(low: low, roomy: geo.size.width >= 700 && !low)
                let layout = aside ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    // Beside the flags, the map runs to the foot of the screen as they do.
                    chart.ignoresSafeArea(edges: aside ? [.leading, .bottom] : .leading).frame(maxWidth: .infinity, maxHeight: .infinity)
                    flags(aside: aside, low: low, width: aside ? min(geo.size.width * 0.3, 340) : geo.size.width)
                }
            }
            .overlay(alignment: .topLeading) { InHand(hand: hand, u: Chart.Fit(map.w, map.h, in: ground.size).u) }
            .coordinateSpace(.named("game"))
        }
        .sensoryFeedback(.success, trigger: round.matched.count)
        .sensoryFeedback(.error, trigger: round.mistakes)
        .sensoryFeedback(.impact(weight: .light), trigger: hand.code) { _, new in new != nil }
        .modifier(Clicks(hand: hand))
    }

    private func header(low: Bool, roomy: Bool) -> some View {
        let words = low ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14)) : AnyLayout(VStackLayout(spacing: 4))
        return HStack(spacing: 4) {
            LeaveButton(leave: leave)
                .frame(minWidth: 70, alignment: .leading)
            words {
                Text(region.name).font(.bodoni(roomy ? 32 : 24, relativeTo: .title2)).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                // The narrowest screens have no room for the last word.
                ViewThatFits(in: .horizontal) {
                    tally(" planted", roomy: roomy)
                    tally("", roomy: roomy)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "\(round.matched.count) of \(round.flags.count) planted, \(Count.chances(round.limit - round.mistakes).lowercased())")
            }
            .frame(maxWidth: .infinity)
            GameClock(play, mistakes: round.mistakes).fixedSize().frame(minWidth: 70, alignment: .trailing)
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .padding(.vertical, low ? 0 : 6)
    }

    private func tally(_ last: String, roomy: Bool) -> some View {
        HStack(spacing: 9) {
            Text("\(round.matched.count) of \(round.flags.count)" + last)
                .font(roomy ? .body : .footnote).foregroundStyle(Theme.haze).monospacedDigit().lineLimit(1)
            Pips(left: round.limit - round.mistakes, of: play.relay?.of ?? round.limit, scale: roomy ? 1.25 : 0.9)
        }
        .fixedSize()
    }

    // MARK: The map

    private var chart: some View {
        GeometryReader { room in
            let laid = fitted.chart(map, round.flags, in: room.size, type: min(type, 19))
            Pointed(laid: laid, done: round.matched, hand: hand, chosen: held != nil, slotted: slotted)
                .contentShape(.rect)
                .onTapGesture { p in
                    slotted = false
                    if let held, let code = laid.aim(at: p, done: round.matched) { plant(held, in: code) }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("game"))
                } action: {
                    ground = $0
                }
                .overlay(alignment: .top) { told }
                // For anyone who cannot see the map: every country, by name.
                .overlay {
                    ForEach(round.names, id: \.self) { code in
                        let s = laid.spots.first { $0.code == code }!
                        Color.clear.frame(width: 30, height: 30)
                            .accessibilityElement()
                            .accessibilityLabel(Atlas.shared[code].spokenName)
                            .accessibilityHint(held == nil ? "Select a flag first" : "Plants the selected flag here")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { if let held { plant(held, in: code) } }
                            .position(x: s.x, y: s.y)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    /// What went wrong, over the map so that nothing has to move for it.
    private var told: some View {
        Text(note)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.wrong)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.paper, in: .capsule)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            .padding(10)
            .opacity(note.isEmpty ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: note.isEmpty)
            .allowsHitTesting(false)
            .accessibilityHidden(note.isEmpty)
            .task(id: note) {
                guard !note.isEmpty else { return }
                try? await Task.sleep(for: .seconds(2.6))
                if !Task.isCancelled { note = "" }
            }
    }

    // MARK: The flags

    private func flags(aside: Bool, low: Bool, width: CGFloat) -> some View {
        let columns = aside ? 2 : 5, gap: CGFloat = aside ? (low ? 8 : 18) : 11, edge: CGFloat = aside ? 20 : 14
        let cell = max(0, (width - 2 * edge - gap * CGFloat(columns - 1)) / CGFloat(columns))
        return Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<10 / columns, id: \.self) { row in
                GridRow {
                    ForEach(round.flags[row * columns..<min((row + 1) * columns, round.flags.count)], id: \.self) {
                        flag($0, cell, tall: aside ? nil : cell / 1.5)
                    }
                }
            }
        }
        .padding(.horizontal, edge)
        .padding(.vertical, low ? 8 : aside ? 18 : 14)
        .frame(width: width)
        .frame(maxHeight: aside ? .infinity : nil)
        .background(Theme.cloud, ignoresSafeAreaEdges: [.bottom, .trailing])
    }

    private func flag(_ code: String, _ width: CGFloat, tall: CGFloat?) -> some View {
        let done = round.matched.contains(code), chosen = held == code
        return ZStack {
            if done {
                RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line)
            } else {
                FlagThumb(code: code)
                    .overlay { if chosen { Rectangle().stroke(Theme.ink, lineWidth: 3) } }
                    .scaleEffect(chosen ? 1.035 : 1)
                    .modifier(Lifted(code: code, hand: hand))
            }
        }
        .frame(width: width, height: tall)
        .frame(maxHeight: tall == nil ? .infinity : nil)
        .offset(x: shaking == code ? 7 : 0)
        .animation(shaking == code ? .linear(duration: 0.06).repeatCount(5, autoreverses: true) : .default, value: shaking)
        .contentShape(.rect)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named("game"))
        } action: {
            tray[code] = $0
        }
        .onTapGesture { if !done { held = chosen ? nil : code } }
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("game")).onChanged { carry(code, $0.location) }.onEnded {
                drop(code, $0.location)
            }, including: done ? .none : .all
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done ? "\(Atlas.shared[code].spokenName), planted" : FlagWords.describe(code))
        .accessibilityHint(done ? "" : "Select, then choose a country")
        .accessibilityAddTraits(done ? [] : chosen ? [.isButton, .isSelected] : .isButton)
    }

    /// A finger would hide what it points at, so the foot of the pole is a little above it. Less so near the foot of the screen, or the
    /// map there could not be reached.
    private func foot(_ p: CGPoint) -> CGPoint {
        let floor = max(ground.maxY, tray.values.map(\.maxY).max() ?? 0)
        return CGPoint(x: p.x, y: p.y - min(46, max(0, floor - p.y) * 0.9))
    }
    /// The country a flag with its foot here is over, and where its holster is if it is close enough to click into it.
    private func under(_ p: CGPoint) -> (code: String, slot: CGPoint?)? {
        let laid = fitted.chart(map, round.flags, in: ground.size, type: min(type, 19))
        let q = CGPoint(x: p.x - ground.minX, y: p.y - ground.minY)
        guard let code = laid.aim(at: q, done: round.matched) else { return nil }
        return (code, laid.click(code, from: q).map { CGPoint(x: $0.x + ground.minX, y: $0.y + ground.minY) })
    }

    private func carry(_ code: String, _ p: CGPoint) {
        guard !round.isLost, hand.code == nil || hand.code == code else { return }
        if hand.code == nil { held = nil; note = ""; hand.code = code }
        // Close to a holster it clicks into it, so that where it would go can be seen before it is let go.
        let p = foot(p), to = under(p), at = to?.slot ?? p
        if to?.slot != nil, !hand.slotted || hand.over != to?.code {
            withAnimation(.easeOut(duration: 0.08)) { hand.foot = at }
        } else if hand.foot != at {
            hand.foot = at
        }
        if hand.slotted != (to?.slot != nil) { hand.slotted = to?.slot != nil }
        if hand.over != to?.code { hand.over = to?.code }
    }

    private func drop(_ code: String, _ p: CGPoint) {
        guard hand.code == code else { return }
        let to = under(foot(p))
        (hand.over, hand.slotted) = (nil, false)
        slotted = to?.slot != nil
        if let to, plant(code, in: to.code) { hand.code = nil; return }
        // Back to its place in the tray.
        guard let home = tray[code] else { hand.code = nil; return }
        withAnimation(.spring(duration: 0.3, bounce: 0.15), completionCriteria: .logicallyComplete) {
            hand.foot = CGPoint(x: home.midX - 20, y: home.midY + 30)
        } completion: {
            if hand.code == code { hand.code = nil }
        }
    }

    /// True when the flag has been planted.
    @discardableResult
    private func plant(_ flag: String, in country: String) -> Bool {
        guard !round.isLost, !round.matched.contains(flag) else { return false }
        held = nil
        if withAnimation(.spring(duration: 0.38, bounce: 0.1), { round.place(country, on: flag) }) {
            note = ""
            if round.isOver { finish(flag) }
            return true
        }
        // It does not say which country that was, or a mistake would give an answer away.
        let left = round.limit - round.mistakes
        note = "Not there." + (left == 1 ? " One chance left." : left > 0 ? Count.penalty(play.relay) : "")
        AccessibilityNotification.Announcement(note).post()
        shaking = flag
        Task {
            try? await Task.sleep(for: .milliseconds(350)); shaking = nil
        }
        if round.isLost { play.lose(round) }
        return false
    }

    private func finish(_ last: String) {
        play.win(round, last: last, pause: .seconds(1), progress) { progress.record($0, region) }
    }

    private func restart() {
        play.again {
            round = FlaggleRound(region)
            held = nil
            note = ""
        }
    }
}

/// The map after a round, with every flag in its place, those that were never reached as well.
struct FinishedMap: View {
    let region: Region, sheet: [FlaggleRound.Marked]

    @Environment(\.horizontalSizeClass) private var width
    @ScaledMetric(relativeTo: .headline) private var type: CGFloat = 15.5

    var body: some View {
        let map = region.map
        GeometryReader { room in
            ChartView(
                laid: LaidChart(map, sheet.map(\.flag), in: room.size, type: min(type, 19)), done: Set(sheet.map(\.flag)),
                mixed: Set(sheet.filter { $0.mark == .mixed }.map(\.flag)))
        }
        // Always as wide as the page, so on a large screen a tall map is given a wider shape.
        .aspectRatio(min(max(map.w / map.h, width == .regular ? 1.25 : 0.9), 1.7), contentMode: .fit)
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityElement()
        .accessibilityLabel("\(region.name), with every flag in its place")
        .accessibilityAddTraits(.isImage)
    }
}

/// The map, with the country under the flag in hand picked out.
private struct Pointed: View {
    let laid: LaidChart, done: Set<String>, hand: Hand, chosen, slotted: Bool

    var body: some View {
        // Until the first flag is planted, the holsters call for the one in hand.
        ChartView(laid: laid, done: done, over: hand.over, slotted: slotted, calling: done.isEmpty && (chosen || hand.code != nil))
    }
}

/// A tick in the fingers as a flag clicks into a holster.
private struct Clicks: ViewModifier {
    let hand: Hand

    func body(content: Content) -> some View {
        content.sensoryFeedback(.selection, trigger: hand.slotted ? hand.over : nil) { _, new in new != nil }
    }
}

private struct Lifted: ViewModifier {
    let code: String, hand: Hand

    func body(content: Content) -> some View { content.opacity(hand.code == code ? 0.3 : 1) }
}

/// The flag in hand, on its pole. It is a little larger than a planted one, and as close to where it will go.
private struct InHand: View {
    let hand: Hand
    /// The size of the flags on the map.
    let u: CGFloat

    var body: some View {
        if let code = hand.code {
            Flicked(code: code, u: u)
                .offset(x: hand.foot.x, y: hand.foot.y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A flag that flicks up out of the tray, past upright and back, with the cloth following the pole. The foot of the pole stays where it
/// is, so it points at the same place throughout. The website's keyframes `flick` and `flap` are the same.
private struct Flicked: View {
    let code: String, u: CGFloat

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var up = false

    private struct Pose {
        /// Of the pole, in degrees from upright, and its size.
        var turn = 115.0, size = 0.4
        /// Of the cloth: how much of its width shows, and how far it hangs, in degrees.
        var width = 0.5, hang = 24.0
    }

    var body: some View {
        if still {
            flag(Pose(turn: 0, size: 1, width: 1, hang: 0))
        } else {
            Color.clear.frame(width: 0, height: 0)
                .keyframeAnimator(initialValue: Pose(), trigger: up) { _, pose in
                    flag(pose)
                } keyframes: { _ in
                    let whip = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.3, y: 0.6), endControlPoint: UnitPoint(x: 0.5, y: 1))
                    KeyframeTrack(\.turn) {
                        LinearKeyframe(-17, duration: 0.213, timingCurve: whip)
                        LinearKeyframe(8, duration: 0.123, timingCurve: .easeInOut)
                        LinearKeyframe(-3, duration: 0.112, timingCurve: .easeInOut)
                        LinearKeyframe(0, duration: 0.112, timingCurve: .easeInOut)
                    }
                    KeyframeTrack(\.size) {
                        LinearKeyframe(1.12, duration: 0.213, timingCurve: whip)
                        LinearKeyframe(0.98, duration: 0.123, timingCurve: .easeInOut)
                        LinearKeyframe(1, duration: 0.112, timingCurve: .easeInOut)
                    }
                    KeyframeTrack(\.width) {
                        LinearKeyframe(0.8, duration: 0.245, timingCurve: .easeInOut)
                        LinearKeyframe(1.06, duration: 0.14, timingCurve: .easeInOut)
                        LinearKeyframe(1, duration: 0.14, timingCurve: .easeInOut)
                    }
                    KeyframeTrack(\.hang) {
                        LinearKeyframe(20, duration: 0.245, timingCurve: .easeInOut)
                        LinearKeyframe(-13, duration: 0.14, timingCurve: .easeInOut)
                        LinearKeyframe(6, duration: 0.14, timingCurve: .easeInOut)
                        LinearKeyframe(-2, duration: 0.105, timingCurve: .easeInOut)
                        LinearKeyframe(0, duration: 0.07, timingCurve: .easeInOut)
                    }
                }
                .onAppear { up = true }
        }
    }

    private func flag(_ pose: Pose) -> some View {
        let aspect = Atlas.shared[code].aspect, high = min(28 * u, 42 * u / aspect), tall = 44 * u
        return ZStack(alignment: .topLeading) {
            Capsule().fill(Theme.ink).frame(width: 3, height: tall).offset(x: -1.5, y: -tall)
            FlagThumb(code: code).frame(width: high * aspect, height: high)
                .transformEffect(CGAffineTransform(a: pose.width, b: tan(pose.hang * .pi / 180), c: 0, d: 1, tx: 0, ty: 0))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
                .offset(x: 1.5, y: -tall)
        }
        .scaleEffect(pose.size, anchor: .topLeading)
        .rotationEffect(.degrees(pose.turn), anchor: .topLeading)
    }
}
