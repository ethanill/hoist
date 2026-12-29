import SwiftUI

/// What a round needs to know when it is one of several, which share a clock and their chances.
struct Relay {
    /// What the clock says as it begins.
    let seconds: Double
    /// How many chances are left, and how many there were at first.
    let left: Int, of: Int
    let leave: () -> Void
    let done: (Gauntlet.Ended, Double) -> Void

    func end(_ round: FlaggleRound, _ seconds: Double) { done(.init(sheet: round.sheet, got: round.matched.count, mistakes: round.mistakes), seconds) }

    /// When a clock was at nothing, for a round that begins once the paint has cleared.
    @MainActor static func start(_ relay: Relay?) -> Date { max(.now, Passage.clears).addingTimeInterval(-(relay?.seconds ?? 0)) }
}

/// The way in to The Gauntlet. Until it is open, this says what has to be done first.
struct GauntletHome: View {
    /// Goes to the Flags tab.
    let browse: () -> Void
    let open: (Game) -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.horizontalSizeClass) private var width
    /// Launch with "-leg 2" to start at the second round.
    @State private var playing = UserDefaults.standard.integer(forKey: "leg") > 0

    var body: some View {
        let locked = progress.gauntletLocked != nil
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Patch(name: "gauntlet", over: progress.gauntletBadge, size: width == .regular ? 230 : 164)
                VStack(alignment: .leading, spacing: 8) {
                    Text("The Gauntlet")
                        .font(.bodoni(58, relativeTo: .largeTitle))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    Text(locked ? "Three rounds, one clock and ten chances for the lot. It won't let you in until you've done both of these."
                         : "Three rounds, one clock and ten chances for the lot. Run out, and it's back to the start.")
                        .fixedSize(horizontal: false, vertical: true)
                    if let best = progress.gauntlet { Text("Best \(best.total.clock)").monospacedDigit().foregroundStyle(Theme.haze).accessibilityLabel("Cleared. Best \(best.total.clock)") }
                }
                if locked { keys } else {
                    Button("Enter The Gauntlet") { Passage.turn { playing = true } }
                        .buttonStyle(FilledButton())
                        .frame(maxWidth: 420)
                    Legs().padding(.top, 6)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .navigationTitle("") // the page says it, larger
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $playing) {
            GauntletGame {
                playing = false
                browse()
            }
        }
    }

    /// The two things that open it, each a way to its game.
    private var keys: some View {
        let hard = progress.best(.hard) != nil, maps = Region.all.count { progress.best($0) != nil }
        return VStack(alignment: .leading, spacing: 26) {
            Button { open(.flaggle) } label: { LegRow(patch: "flaggle", title: "Flaggle on Hard", text: hard ? "Finished" : "Not finished yet", state: hard ? .done : .now) }
            Button { open(.orienteering) } label: {
                LegRow(patch: "orienteering", title: "\(Gauntlet.maps) maps", text: maps == 0 ? "None finished yet" : "\(maps) finished" + (maps < Gauntlet.maps ? ", \(Gauntlet.maps - maps) to go" : ""), state: maps >= Gauntlet.maps ? .done : .now)
            }
        }
        .buttonStyle(.plain)
    }
}

/// One thing to be done, with the patch of its game.
private struct LegRow: View {
    enum State { case done, now, later }
    let patch: String, title: String, text: String, state: State

    var body: some View {
        HStack(spacing: 16) {
            Patch(name: patch, size: 82)
                .opacity(state == .later ? 0.4 : 1)
                .background(Theme.paper, in: .circle) // over the stitch
                .overlay(alignment: .bottomTrailing) { if state == .done { MarkBadge(mark: .right, size: 21).padding(2.5).background(Theme.paper, in: .circle).offset(x: 2) } }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.bodoni(27, relativeTo: .title2))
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

/// The three rounds, joined by a running stitch. During a run it shows how far that has got.
private struct Legs: View {
    var run: Gauntlet?

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(Gauntlet.Leg.allCases) { leg in
                LegRow(patch: ["flaggle", "orienteering", "pairs"][leg.rawValue], title: ["Flaggle", "Orienteering", "False Flag"][leg.rawValue], text: text(leg), state: state(leg))
            }
        }
        .background(alignment: .leading) {
            Line().stroke(Theme.haze.opacity(0.7), style: StrokeStyle(lineWidth: 3, dash: [6, 4])).frame(width: 3).padding(.leading, 35.5).padding(.vertical, 40)
        }
    }

    private func state(_ leg: Gauntlet.Leg) -> LegRow.State {
        guard let run else { return .now }
        return leg.rawValue < run.rounds.count ? .done : leg == run.next ? .now : .later
    }

    private func text(_ leg: Gauntlet.Leg) -> String {
        if let run, run.rounds.indices.contains(leg.rawValue) {
            let r = run.rounds[leg.rawValue], slips = r.mistakes == 0 ? "no mistakes" : r.mistakes == 1 ? "1 mistake" : "\(r.mistakes) mistakes"
            return "\(r.got) \(["matched", "planted", "right"][leg.rawValue]), \(slips)"
        }
        switch leg {
        case .flaggle: return "25 flags, on Hard"
        case .map: return run.map { "Your map: \($0.region.name)" } ?? "Ten flags, on any map it likes"
        case .pairs: return "Ten pairs, the closest we have"
        }
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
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
    @State private var passport = false
    @State private var asking = false
    /// The flag being read about after the run. Going back from it returns to the results as they were left.
    @State private var reading: [FlagStep] = []

    var body: some View {
        Group {
            if over { results } else if !paused, let leg = run.next { round(leg) } else { pause.dynamicTypeSize(...DynamicTypeSize.xxLarge) }
        }
        .background(Theme.paper.ignoresSafeArea())
        .alert("Leave The Gauntlet?", isPresented: $asking) {
            Button("Leave", role: .destructive) { dismiss() }
            Button("Keep going", role: .cancel) {}
        } message: { Text("You'll have to start again from round one.") }
    }

    private static func begin() -> Gauntlet {
        var run = Gauntlet()
        for i in 0..<min(2, max(0, UserDefaults.standard.integer(forKey: "leg") - 1)) { run.end(.init(sheet: [], got: [25, 10][i], mistakes: [4, 1][i]), at: [372, 451][i]) }
        return run
    }

    @ViewBuilder private func round(_ leg: Gauntlet.Leg) -> some View {
        let relay = Relay(seconds: run.seconds, left: run.left, of: Gauntlet.chances, leave: leave, done: end)
        switch leg {
        case .flaggle: FlaggleGame(difficulty: .hard, relay: relay, browse: browse)
        case .map: OrienteeringGame(region: run.region, relay: relay, browse: browse)
        case .pairs: PairsGame(relay: relay).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    /// Nobody loses a whole round to a slip of the thumb.
    private func leave() { if run.rounds.isEmpty { dismiss() } else { asking = true } }

    /// A round is over. It has been painted over already if it was won.
    private func end(_ round: Gauntlet.Ended, _ seconds: Double) {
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
            (paused, over, stamps) = (false, false, [])
        }
    }

    // MARK: Between rounds

    private var pause: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(run.rounds.count == 1 ? "One down, two\u{a0}to\u{a0}go" : "Two down, one\u{a0}to\u{a0}go").font(.bodoni(46, relativeTo: .largeTitle)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("The clock has stopped. Take a breath.").padding(.top, 10)
                HStack(spacing: 16) {
                    Pips(left: run.left, of: Gauntlet.chances, scale: 1.8)
                    Text(run.left == 1 ? "1 chance left" : "\(run.left) left").fontWeight(.semibold).foregroundStyle(run.left <= 2 ? Theme.wrong : Theme.ink)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(run.left == 1 ? "1 chance left" : "\(run.left) chances left")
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
                Button(action: leave) { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel("Leave the game")
                Spacer()
                Text(run.seconds.clock).font(.title2.weight(.medium)).monospacedDigit().accessibilityLabel("Time so far: \(run.seconds.clock)")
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
        NavigationStack(path: $reading) {
            RoundResult(title: title, how: how, sheets: zip(run.rounds, ["You said", "You tried", "You picked"]).map { .init(marks: $0.sheet, tried: $1) }, stamps: stamps,
                        picture: run.rounds.count > 1 && !run.rounds[1].sheet.isEmpty ? AnyView(FinishedMap(region: run.region, sheet: run.rounds[1].sheet)) : nil,
                        passport: { passport = true }, open: { c in Passage.turn(.pageOwn) { reading.append(.flag(c)) } }, browse: browse, again: again) { dismiss() }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .paperPage()
                .withoutBar()
                .navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $reading) }
                .fullScreenCover(isPresented: $passport) { NavigationStack { PassportView(onTop: true) { passport = false } } }
        }
    }

    private var how: Text {
        guard let score = run.score else { return Text("Round \(run.last?.number ?? "") got you, with \(run.got) of \(Gauntlet.flags) flags done. Go again?") }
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
            Button(action: relay.leave) { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel("Leave the game")
            VStack(alignment: .leading, spacing: -1) {
                TimelineView(.periodic(from: since ?? .now, by: 1)) { t in
                    Text((seconds + max(0, since.map { t.date.timeIntervalSince($0) } ?? 0)).clock).font(.title2.weight(.medium))
                }
                Text("\(i + 1) of \(round.questions.count)").font(.caption).foregroundStyle(Theme.haze).accessibilityLabel("Pair \(i + 1) of \(round.questions.count)")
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
            let ended = Gauntlet.Ended(sheet: round.sheet, got: round.got, mistakes: round.mistakes)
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
