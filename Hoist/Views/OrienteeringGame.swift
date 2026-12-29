import SwiftUI

/// The flag in hand. Only what shows it has to follow every move.
@Observable private final class Hand {
    var code: String?
    /// The foot of the pole, which is what points.
    var foot = CGPoint.zero
    var over: String?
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
    /// Set when this is one round of The Gauntlet.
    let relay: Relay?
    /// Leaves the game for the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State private var round: FlaggleRound
    /// When the clock was at nothing.
    @State private var start: Date
    /// There is no score for a round that too many mistakes ended.
    @State private var result: (score: Score?, best: Bool)?
    @State private var opens = false
    /// What the round has earned, and whether the passport is open over its results.
    @State private var stamps: [String] = []
    @State private var passport = false
    @State private var hand = Hand()
    @State private var fitted = Fitted()
    /// Chosen with a tap, to be planted with another.
    @State private var held: String?
    @State private var shaking: String?
    @State private var note = ""
    /// Where the map and the flags in the tray are on the screen.
    @State private var ground = CGRect.zero
    @State private var tray: [String: CGRect] = [:]
    /// The flag being read about after the round. Going back from it returns to the results as they were left.
    @State private var reading: [FlagStep] = []

    @ScaledMetric(relativeTo: .headline) private var type: CGFloat = 15.5

    private let map: RegionMap

    init(region: Region, relay: Relay? = nil, browse: @escaping () -> Void) {
        self.region = region
        self.relay = relay
        self.browse = browse
        map = Atlas.load("maps/\(region.id)", RegionMap.self)
        _round = State(initialValue: FlaggleRound(region, limit: relay?.left))
        _start = State(initialValue: Relay.start(relay))
    }

    var body: some View {
        Group {
            if let result {
                NavigationStack(path: $reading) {
                    RoundResult(round: round, score: result.score, isBest: result.best, stamps: stamps, flawless: result.score?.mistakes == 0 ? region.name : nil, opens: opens, words: .init(done: "planted", said: "You tried", fastest: "Your fastest on this map yet."), picture: AnyView(FinishedMap(region: region, sheet: round.sheet)),
                                passport: { passport = true }, open: { c in Passage.turn(.pageOwn) { reading.append(.flag(c)) } }, browse: browse, again: restart) { dismiss() }
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .paperPage()
                        .withoutBar()
                        .navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $reading) }
                        .fullScreenCover(isPresented: $passport) { NavigationStack { PassportView(onTop: true) { passport = false } } }
                }
            } else {
                game.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .background(Theme.paper.ignoresSafeArea())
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
            .overlay(alignment: .topLeading) { InHand(hand: hand) }
            .coordinateSpace(.named("game"))
        }
        .sensoryFeedback(.success, trigger: round.matched.count)
        .sensoryFeedback(.error, trigger: round.mistakes)
        .sensoryFeedback(.impact(weight: .light), trigger: hand.code) { _, new in new != nil }
    }

    private func header(low: Bool, roomy: Bool) -> some View {
        let words = low ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14)) : AnyLayout(VStackLayout(spacing: 1))
        return HStack(spacing: 4) {
            Button { if let relay { relay.leave() } else { dismiss() } } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                .accessibilityLabel("Leave the game")
                .frame(minWidth: 70, alignment: .leading)
            words {
                Text(region.name).font(.bodoni(roomy ? 32 : 24, relativeTo: .title2)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                HStack(spacing: 9) {
                    // Ten chances take the room of the last word.
                    Text("\(round.matched.count) of \(round.flags.count)" + (relay == nil || roomy ? " planted" : "")).font(roomy ? .body : .footnote).foregroundStyle(Theme.haze).monospacedDigit().lineLimit(1)
                    Pips(left: round.limit - round.mistakes, of: relay?.of ?? round.limit)
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(round.matched.count) of \(round.flags.count) planted, \(round.limit - round.mistakes) chances left")
            }
            .frame(maxWidth: .infinity)
            TimelineView(.periodic(from: start, by: 1)) { t in
                Text(max(relay?.seconds ?? 0, t.date.timeIntervalSince(start)).clock).font(.title2.weight(.medium)).monospacedDigit().fixedSize()
            }
            .frame(minWidth: 70, alignment: .trailing)
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .padding(.vertical, low ? 0 : 6)
    }

    // MARK: The map

    private var chart: some View {
        GeometryReader { room in
            let laid = fitted.chart(map, round.flags, in: room.size, type: min(type, 19))
            Pointed(laid: laid, done: round.matched, hand: hand)
                .contentShape(.rect)
                .onTapGesture { p in if let held, let code = laid.aim(at: p, done: round.matched) { plant(held, in: code) } }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("game")) } action: { ground = $0 }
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
                GridRow { ForEach(round.flags[row * columns..<min((row + 1) * columns, round.flags.count)], id: \.self) { flag($0, cell, tall: aside ? nil : cell / 1.5) } }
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
            if done { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line) } else {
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
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("game")) } action: { tray[code] = $0 }
        .onTapGesture { if !done { held = chosen ? nil : code } }
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("game")).onChanged { carry(code, $0.location) }.onEnded { drop(code, $0.location) }, including: done ? .none : .all)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done ? "\(Atlas.shared[code].spokenName), planted" : FlagWords.describe(code))
        .accessibilityHint(done ? "" : "Select, then choose a country")
        .accessibilityAddTraits(done ? [] : chosen ? [.isButton, .isSelected] : .isButton)
    }

    /// A finger would hide what it points at, so the foot of the pole is a little above it. Less so near the foot of the screen, or the map there
    /// could not be reached.
    private func foot(_ p: CGPoint) -> CGPoint {
        let floor = max(ground.maxY, tray.values.map(\.maxY).max() ?? 0)
        return CGPoint(x: p.x, y: p.y - min(46, max(0, floor - p.y) * 0.9))
    }
    private func under(_ p: CGPoint) -> String? {
        fitted.chart(map, round.flags, in: ground.size, type: min(type, 19)).aim(at: CGPoint(x: p.x - ground.minX, y: p.y - ground.minY), done: round.matched)
    }

    private func carry(_ code: String, _ p: CGPoint) {
        guard !round.isLost, hand.code == nil || hand.code == code else { return }
        if hand.code == nil { held = nil; note = ""; hand.code = code }
        hand.foot = foot(p)
        let over = under(hand.foot)
        if hand.over != over { hand.over = over }
    }

    private func drop(_ code: String, _ p: CGPoint) {
        guard hand.code == code else { return }
        let to = under(foot(p))
        hand.over = nil
        if let to, plant(code, in: to) { hand.code = nil; return }
        // Back to its place in the tray.
        guard let home = tray[code] else { hand.code = nil; return }
        withAnimation(.spring(duration: 0.3, bounce: 0.15), completionCriteria: .logicallyComplete) { hand.foot = CGPoint(x: home.midX - 40, y: home.midY + 76) } completion: { if hand.code == code { hand.code = nil } }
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
        note = "Not there." + (left == 1 ? " One chance left." : left > 0 ? " +10 seconds" : "")
        AccessibilityNotification.Announcement(note).post()
        shaking = flag
        Task { try? await Task.sleep(for: .milliseconds(350)); shaking = nil }
        if round.isLost { lose() }
        return false
    }

    /// No score, and no painting either: that is for a round that was won.
    private func lose() {
        let seconds = Date.now.timeIntervalSince(start)
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            if let relay { return relay.end(round, seconds) }
            withAnimation { result = (nil, false) }
        }
    }

    private func finish(_ last: String) {
        let s = Score(seconds: Date.now.timeIntervalSince(start), mistakes: round.mistakes)
        if let relay {
            Task {
                try? await Task.sleep(for: .seconds(1))
                Passage.turn(.only(.country(last))) { relay.end(round, s.seconds) }
            }
            return
        }
        let shut = progress.gauntletLocked != nil, best = progress.record(s, region)
        opens = shut && progress.gauntletLocked == nil
        stamps = progress.news
        progress.sawNews()
        Task {
            try? await Task.sleep(for: .seconds(1))
            Passage.turn(.only(.country(last))) { withAnimation { result = (s, best) } }
        }
    }

    private func restart() {
        Passage.turn {
            round = FlaggleRound(region)
            stamps = []
            note = ""
            start = Relay.start(nil)
            result = nil
        }
    }
}

/// The map after a round, with every flag in its place, those that were never reached as well.
struct FinishedMap: View {
    let region: Region, sheet: [FlaggleRound.Marked]

    @Environment(\.horizontalSizeClass) private var width
    @ScaledMetric(relativeTo: .headline) private var type: CGFloat = 15.5

    var body: some View {
        let map = Atlas.load("maps/\(region.id)", RegionMap.self)
        GeometryReader { room in
            ChartView(laid: LaidChart(map, sheet.map(\.flag), in: room.size, type: min(type, 19)), done: Set(sheet.map(\.flag)), mixed: Set(sheet.filter { $0.mark == .mixed }.map(\.flag)))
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
    let laid: LaidChart, done: Set<String>, hand: Hand

    var body: some View { ChartView(laid: laid, done: done, over: hand.over) }
}

private struct Lifted: ViewModifier {
    let code: String, hand: Hand

    func body(content: Content) -> some View { content.opacity(hand.code == code ? 0.3 : 1) }
}

/// The flag in hand, on its pole.
private struct InHand: View {
    let hand: Hand

    var body: some View {
        if let code = hand.code {
            let aspect = Atlas.shared[code].aspect, high = min(60, 92 / aspect)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.ink).frame(width: 3, height: 104).offset(x: -1.5, y: -104)
                FlagThumb(code: code).frame(width: high * aspect, height: high).shadow(color: .black.opacity(0.3), radius: 8, y: 6).offset(x: 1.5, y: -104)
            }
            .offset(x: hand.foot.x, y: hand.foot.y)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
