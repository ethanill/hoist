import SwiftUI

extension Gauntlet.Leg {
    var name: String {
        switch self {
        case .flaggle: "Flaggle";
        case .map: "Orienteering";
        case .pairs: "False Flag"
        }
    }
    var patch: String {
        switch self {
        case .flaggle: "flaggle";
        case .map: "orienteering";
        case .pairs: "pairs"
        }
    }
    /// What is said of a flag that was got right, and of one that was not.
    var got: String {
        switch self {
        case .flaggle: "matched";
        case .map: "planted";
        case .pairs: "right"
        }
    }
    var tried: String {
        switch self {
        case .flaggle: "You said";
        case .map: "You tried";
        case .pairs: "You picked"
        }
    }
}

/// The way in to The Gauntlet, once it is open: the beast itself. Until then its panel on the Games page says what has to be done first,
/// and leads nowhere.
struct GauntletHome: View {
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.horizontalSizeClass) private var width
    /// Launch with "-leg 2" to start at the second round.
    @State private var playing = UserDefaults.standard.integer(forKey: "leg") > 0
    @State private var mood = Beast.Mood()
    /// Where its eyes are in the window.
    @State private var face = CGRect.zero

    var body: some View {
        GeometryReader { room in
            // It is as big as the screen lets it be, whole.
            let k = min(max(min(room.size.width / 390, room.size.height / 590), 0.86), 1.7), wide = room.size.width > 760 * k
            ScrollView {
                VStack(spacing: 0) {
                    BeastEyes(mood: mood, scale: wide ? 1.3 * k : k, still: playing)
                        .anchorPreference(key: Eyes.self, value: .center) { $0 }
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .global)
                        } action: {
                            face = $0
                        }
                    words(k)
                    BeastButton(title: "Enter", mood: mood, scale: k, still: playing, action: enter)
                        .accessibilityLabel("Enter The Gauntlet")
                        .overlay(alignment: .bottom) { if progress.gauntlet != nil { ribbon(k) } }
                        .padding(.top, 24 * k)
                    rounds(k).padding(.top, 40 * k)
                }
                .padding(.top, 26 * k)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, minHeight: room.size.height)
                .backgroundPreferenceValue(Eyes.self) { eyes in
                    // It goes on under the bars, and past the end of the page for anyone who pulls it.
                    let over: CGFloat = 320
                    GeometryReader { g in
                        let at = eyes.map { g[$0] } ?? .zero
                        BeastBack(eyes: CGPoint(x: at.x, y: at.y + over), scale: k)
                            .frame(width: g.size.width, height: g.size.height + 2 * over)
                            .offset(y: -over)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .background(Color(RGB(hex: "#1F2D3B")).ignoresSafeArea())
        .background(
            TouchWatcher { p in
                guard !playing, face != .zero else { return }
                mood.see(CGPoint(x: (p.x - face.midX) / (face.width * 0.55), y: (p.y - face.midY) / (face.width * 0.9)))
            }
        )
        .foregroundStyle(Beast.bone)
        .environment(\.colorScheme, .dark)  // whatever the reader has chosen
        .navigationTitle("")  // the page says it, larger
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar, .tabBar)
        .background(Night())
        .onChange(of: playing) { if !playing { mood.rest() } }
        .fullScreenCover(isPresented: $playing) {
            GauntletGame {
                playing = false
                browse()
            }
            .tint(nil)
        }
    }

    /// Where its eyes are on the page.
    private struct Eyes: PreferenceKey {
        static let defaultValue: Anchor<CGPoint>? = nil
        static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
    }

    private func enter() {
        mood.want = 2
        Passage.bite { playing = true }
    }

    private func words(_ k: CGFloat) -> some View {
        VStack(spacing: 6 * k) {
            Text("The Gauntlet")
                .font(.bodoni(58 * k, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 3)
            VStack(spacing: 1) {
                Text("Three rounds, one clock, ten chances.")
                if let best = progress.gauntlet {
                    Text("Best \(best.total.clock)").monospacedDigit().accessibilityLabel("Cleared. Best \(best.total.clock)")
                } else {
                    Text("Make them last.")
                }
            }
            .font(width == .regular ? .title3 : .body)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
        }
        .padding(.horizontal, 16)
    }

    private func ribbon(_ k: CGFloat) -> some View {
        Image(uiImage: Beast.part("cleared")).resizable().scaledToFit().frame(width: 214 * k)
            .offset(y: 38 * k)  // half on the lip and half below it
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func rounds(_ k: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Gauntlet.Leg.allCases) { leg in
                VStack(spacing: 7 * k) {
                    Patch(name: leg.patch, size: 84 * k)
                    Text(leg.name).font(.bodoni(18 * k, relativeTo: .headline)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background(alignment: .top) {
            Stitch(.horizontal, Color(RGB(hex: "#8797A8"))).padding(.horizontal, 60 * k).padding(.top, 36 * k)
        }
        .frame(width: 354 * k)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("The rounds: Flaggle, Orienteering and False Flag")
    }
}

/// The running stitch from one patch to the next.
private struct Stitch: View {
    let way: Axis, colour: Color
    init(_ way: Axis, _ colour: Color) { (self.way, self.colour) = (way, colour) }

    var body: some View {
        GeometryReader { room in
            let mid = CGPoint(x: room.size.width / 2, y: room.size.height / 2)
            Path {
                $0.move(to: way == .horizontal ? CGPoint(x: 0, y: mid.y) : CGPoint(x: mid.x, y: 0))
                $0.addLine(to: way == .horizontal ? CGPoint(x: room.size.width, y: mid.y) : CGPoint(x: mid.x, y: room.size.height))
            }
            .stroke(colour, style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
        }
        .frame(width: way == .vertical ? 3 : nil, height: way == .horizontal ? 3 : nil)
    }
}

/// Makes the glass of the back button dark too, which the colour scheme of a toolbar leaves as it is on an iPhone. Only while this page is
/// on show.
private struct Night: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Shade { Shade() }
    func updateUIViewController(_ shade: Shade, context: Context) {}

    final class Shade: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            navigationController?.view.overrideUserInterfaceStyle = .dark
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            navigationController?.view.overrideUserInterfaceStyle = .unspecified
        }
    }
}

/// One round, with the patch of its game.
private struct LegRow: View {
    enum State { case done, now, later }
    let leg: Gauntlet.Leg, text: String, state: State

    var body: some View {
        HStack(spacing: 16) {
            Patch(name: leg.patch, size: 82)
                .opacity(state == .later ? 0.4 : 1)
                .background(Theme.paper, in: .circle)  // over the stitch
                .overlay(alignment: .bottomTrailing) {
                    if state == .done { MarkBadge(mark: .right, size: 21).padding(2.5).background(Theme.paper, in: .circle).offset(x: 2) }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(leg.name).font(.bodoni(27, relativeTo: .title2))
                Text(text).font(.subheadline).monospacedDigit()
            }
            .foregroundStyle(state == .later ? Theme.haze : Theme.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// How far a run has got: the three rounds, joined by a running stitch.
private struct Legs: View {
    let run: Gauntlet

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(Gauntlet.Leg.allCases) { leg in
                LegRow(leg: leg, text: text(leg), state: state(leg))
            }
        }
        .background(alignment: .leading) {
            Stitch(.vertical, Theme.haze.opacity(0.7)).padding(.leading, 35.5).padding(.vertical, 40)
        }
    }

    private func state(_ leg: Gauntlet.Leg) -> LegRow.State {
        leg.rawValue < run.rounds.count ? .done : leg == run.next ? .now : .later
    }

    private func text(_ leg: Gauntlet.Leg) -> String {
        if run.rounds.indices.contains(leg.rawValue) {
            let r = run.rounds[leg.rawValue]
            return "\(r.got) \(leg.got), \(Count.mistakes(r.mistakes))"
        }
        switch leg {
        case .flaggle: return "25 flags, on Hard"
        case .map: return "Your map: \(run.region.name)"
        case .pairs: return "Ten pairs, the closest we have"
        }
    }
}

/// One run through The Gauntlet: the rounds, the pauses between them and the results.
struct GauntletGame: View {
    /// Leaves the game for the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var run = GauntletGame.begin()
    /// Between rounds the clock stands still.
    @State private var paused = false
    @State private var over = false
    @State private var title = ""
    @State private var isBest = false
    @State private var stamps: [String] = []
    @State private var asking = false
    /// Counts the runs, so that each starts with everything new.
    @State private var turn = 0

    var body: some View {
        Group {
            if over {
                results
            } else if !paused, let leg = run.next {
                round(leg).id(turn)
            } else {
                pause.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .background(Theme.paper.ignoresSafeArea())
        .warnsBeforeLeaving(
            $asking, "Leave The Gauntlet?", "This run will be lost, and the next one starts from round one.", restart: again
        ) { dismiss() }
    }

    private static func begin() -> Gauntlet {
        var run = Gauntlet()
        for i in 0..<min(2, max(0, UserDefaults.standard.integer(forKey: "leg") - 1)) {
            run.end(.init(sheet: [], got: [25, 10][i], mistakes: [4, 1][i]), at: [372, 451][i])
        }
        return run
    }

    @ViewBuilder private func round(_ leg: Gauntlet.Leg) -> some View {
        let mine = turn
        // The end of a round comes a moment after its last flag, and there may be a new run by then.
        let relay = Relay(seconds: run.seconds, left: run.left, of: Gauntlet.chances, leave: { asking = true }) {
            if mine == turn { end($0, $1) }
        }
        switch leg {
        case .flaggle: FlaggleGame(difficulty: .hard, relay: relay, browse: browse)
        case .map: OrienteeringGame(region: run.region, relay: relay, browse: browse)
        case .pairs: PairsGame(relay: relay).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    /// A round is over. It has been painted over already if it was won.
    private func end(_ round: Gauntlet.Ended, _ seconds: Double) {
        asking = false
        run.end(round, at: seconds)
        if let score = run.score {
            let before = progress.gauntlet
            isBest = progress.record(gauntlet: score)
            title = isBest && before != nil ? "New best time!" : "You survived!"
            stamps = progress.news
            progress.sawNews()
            over = true
        } else if run.isLost {
            title = "Out of chances"
            withAnimation { over = true }
        } else {
            paused = true
        }
    }

    private func again() {
        Passage.turn {
            run = Gauntlet()
            turn += 1
            (paused, over, stamps) = (false, false, [])
        }
    }

    // MARK: Between rounds

    private var pause: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(run.rounds.count == 1 ? "One down, two\u{a0}to\u{a0}go" : "Two down, one\u{a0}to\u{a0}go")
                    .font(.bodoni(46, relativeTo: .largeTitle)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("The clock has stopped. Take a breath.").padding(.top, 10)
                HStack(spacing: 16) {
                    Pips(left: run.left, of: Gauntlet.chances, scale: 2)
                    Text(run.left == 1 ? "1 chance left" : "\(run.left) left").fontWeight(.semibold)
                        .foregroundStyle(run.left <= 2 ? Theme.wrong : Theme.ink)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Count.chances(run.left))
                .padding(.vertical, 26)
                Legs(run: run)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                LeaveButton { asking = true }
                Spacer()
                Text(run.seconds.clock).font(.title2.weight(.medium)).monospacedDigit()
                    .accessibilityLabel("Time so far: \(run.seconds.clock)")
            }
            .foregroundStyle(Theme.ink)
            .padding(.leading, 8)
            .padding(.trailing, 20)
            .background(Theme.paper)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Start round \(run.next?.number ?? "")") { Passage.turn { paused = false } }
                .buttonStyle(FilledButton())
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(Theme.paper)
        }
    }

    // MARK: Afterwards

    private var results: some View {
        let sheets = zip(run.rounds, Gauntlet.Leg.allCases).map { RoundResult.Sheet(marks: $0.sheet, tried: $1.tried) }
        let planted = sheets.count > Gauntlet.Leg.map.rawValue ? sheets[Gauntlet.Leg.map.rawValue].marks : []
        return RoundResult(
            title: title, how: how, sheets: sheets, stamps: stamps,
            map: planted.isEmpty ? nil : FinishedMap(region: run.region, sheet: planted),
            browse: browse, again: again
        ) { dismiss() }
    }

    private var how: Text {
        guard let score = run.score else {
            return Text("Round \(run.last?.number ?? "") got you, with \(run.got) of \(Gauntlet.flags) flags done. Go again?")
        }
        return RoundResult.how(score, then: title == "New best time!" ? " Your fastest run yet." : "")
    }
}

/// The last round: ten pairs, with the clock stopped while the reader is told how to tell them apart.
private struct PairsGame: View {
    let relay: Relay
    @State private var round: PairRound
    /// What had gone by when the clock last stopped, and when it started again.
    @State private var seconds: Double
    @State private var since: Date? = max(.now, Passage.clears)
    @State private var i = 0
    /// The end has been painted, or is about to be.
    @State private var leaving = false

    init(relay: Relay) {
        self.relay = relay
        _round = State(initialValue: PairRound(limit: relay.left))
        _seconds = State(initialValue: relay.seconds)
    }

    var body: some View {
        let q = round.questions[i], picked = round.picked.count > i ? round.picked[i] : nil
        VStack(spacing: 12) {
            header
            Suspects(flags: q.flags, asked: q.asked, picked: picked, pick: pick).id(i)
            Button(round.isLost ? "See how it went" : i == round.questions.count - 1 ? "Finish" : "Next pair", action: next)
                .buttonStyle(FilledButton())
                .disabled(picked == nil)
        }
        .foregroundStyle(Theme.ink)
        .padding([.horizontal, .bottom], 20)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        HStack(spacing: 14) {
            LeaveButton(leave: relay.leave)
            VStack(alignment: .leading, spacing: -1) {
                GameClock(before: seconds, since: since)
                Text("\(i + 1) of \(round.questions.count)").font(.caption).foregroundStyle(Theme.haze)
                    .accessibilityLabel("Pair \(i + 1) of \(round.questions.count)")
            }
            .monospacedDigit()
            .fixedSize()
            Spacer()
            Chances(left: round.limit - round.mistakes, of: relay.of)
        }
        .padding(.leading, -14)
        .frame(minHeight: 50)
    }

    private func pick(_ flag: String) {
        guard round.picked.count == i else { return }
        seconds += max(0, since.map { Date.now.timeIntervalSince($0) } ?? 0)
        since = nil
        round.pick(flag)
    }

    private func next() {
        guard !leaving else { return }
        if round.isLost || round.isOver {
            leaving = true
            let ended = Gauntlet.Ended(round)
            // Only a round that was won is painted.
            if round.isLost { relay.done(ended, seconds) } else { Passage.turn { relay.done(ended, seconds) } }
        } else {
            i += 1
            since = .now
        }
    }
}

/// Says that The Gauntlet has opened, among the results of the round that opened it.
struct GauntletNotice: View {
    var body: some View {
        HStack(spacing: 14) {
            Patch(name: "gauntlet", size: 62)
            VStack(alignment: .leading, spacing: 1) {
                Text("The Gauntlet is open").font(.headline)
                Text("It's waiting for you on the Games page.").font(.subheadline).foregroundStyle(Theme.haze)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 12)
        .padding(.trailing, 18)
        .padding(.vertical, 12)
        .background(Theme.cloud, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}
