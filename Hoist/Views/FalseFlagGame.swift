import SwiftUI

/// False Flag: every pair that is easy to mix up, in any order, against the clock. It stops while the reader is told how to tell a pair apart,
/// and then the next pair comes up by itself, or sooner with a tap.
struct FalseFlagGame: View {
    /// The reader is being asked about leaving The Gauntlet, so nothing moves on.
    let held: Bool
    /// Leaves the game for the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switches
    @State private var round: PairRound
    @State private var play: Play
    /// The pair on show.
    @State private var i = 0
    /// When this pair came up, and when the last flag was picked.
    @State private var asked = max(.now, Passage.clears)
    @State private var answered = Date.distantPast
    @State private var note = ""
    @State private var asking = false

    /// `relay` is for a round of The Gauntlet, which has only the closest pairs.
    init(relay: Relay? = nil, held: Bool = false, browse: @escaping () -> Void) {
        (self.held, self.browse) = (held, browse)
        _round = State(initialValue: relay.map { PairRound(limit: $0.left, closest: true) } ?? PairRound())
        _play = State(initialValue: Play(relay))
    }

    var body: some View {
        Group {
            if let ending = play.ending {
                RoundResult(
                    round: round, ending: ending, flawless: "False Flag",
                    words: .init(done: "spotted", said: "You picked", fastest: "Your fastest round yet."),
                    browse: browse, again: restart, done: quit
                )
            } else {
                game.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .background(Theme.paper.ignoresSafeArea())
        .warnsBeforeLeaving(
            $asking, text: play.since == nil ? "This round will be lost." : "This round will be lost.\nThe clock is still ticking.",
            restart: restart, leave: quit
        )
        .whenLate(play.deadline(after: round.mistakes)) {
            round.runOut()
            note = "Time's up."
            play.lose(round)
        }
    }

    private func quit() {
        Passage.turn {
            progress.sawNews()  // a round that is left tells of nothing
            dismiss()
        }
    }

    /// Once a round is over, there is nothing left to lose.
    private func leave() {
        if let relay = play.relay { relay.leave() } else if round.isOver || round.isLost { quit() } else { asking = true }
    }

    private var picked: String? { round.picked.count > i ? round.picked[i] : nil }
    /// Nobody is hurried who has the page read to them, or who gets about it step by step. They have a button instead.
    private var takesTime: Bool { voiceOver || switches }
    /// How long the tip stays on show, while the reader is there to read it.
    private var rest: Double? {
        guard let picked, !takesTime, !asking, !held, phase == .active else { return nil }
        return picked == round.questions[i].asked ? PairRound.rest.right : PairRound.rest.wrong
    }

    private var game: some View {
        let q = round.questions[i]
        return VStack(spacing: 12) {
            header
            VStack(spacing: 20) {
                Text("Which one is \(Atlas.shared[q.asked].spokenName)?")
                    .font(.bodoni(38, relativeTo: .largeTitle))
                    .multilineTextAlignment(.center)
                    .padding(.top, 16)
                    .animation(nil, value: i)  // only the flags drop
                Spacer(minLength: 0)
                // One on top of the other, as the last pair drops out of sight behind the next.
                ZStack {
                    Suspects(flags: q.flags, asked: q.asked, picked: picked, pick: pick).id("\(play.began) \(i)")
                        .transition(.asymmetric(insertion: .identity, removal: .offset(y: 34).combined(with: .opacity)))
                }
                Text(picked.map { ($0 == q.asked ? "Yes! " : "Caught out. ") + (LookAlike.tell(q.flags[0], q.flags[1]) ?? "") } ?? " ")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 72, alignment: .top)
                    .animation(nil, value: i)
                Spacer(minLength: 0)
            }
            if takesTime {
                Button(round.isLost ? "See how it went" : i == round.size - 1 ? "Finish" : "Next pair", action: next)
                    .buttonStyle(FilledButton())
                    .disabled(picked == nil)
            } else {
                ZStack { if let rest, !still { TipThread(time: rest) } }
                    .frame(width: 116, height: 2)
                    .padding(.bottom, 12)
            }
        }
        .contentShape(.rect)
        // Not at once, or tapping twice on a flag would skip what there is to read.
        .onTapGesture { if !takesTime, Date.now.timeIntervalSince(answered) > 0.4 { next() } }
        .task(id: rest.map { _ in i }) {
            guard let rest else { return }
            try? await Task.sleep(for: .seconds(rest))
            if !Task.isCancelled { next() }
        }
        .task(id: answered) {
            // Once the answer has been seen, there is time to get the next pair ready.
            guard picked != nil, !still, !round.isLost, i + 1 < round.size else { return }
            try? await Task.sleep(for: .seconds(0.3))
            if !Task.isCancelled, i + 1 < round.size { Raising.getReady(round.questions[i + 1].flags) }
        }
        .foregroundStyle(Theme.ink)
        .padding([.horizontal, .bottom], 20)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        HStack(spacing: 14) {
            LeaveButton(leave: leave)
            VStack(alignment: .leading, spacing: -1) {
                GameClock(play, mistakes: round.mistakes)
                Text("\(i + 1) of \(round.size)").font(.caption).foregroundStyle(Theme.haze)
                    .accessibilityLabel("Pair \(i + 1) of \(round.size)")
            }
            .monospacedDigit()
            .fixedSize()
            Text(note).font(.footnote).multilineTextAlignment(.center).foregroundStyle(Theme.wrong).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            Chances(left: round.limit - round.mistakes, of: play.relay?.of ?? round.limit)
        }
        .padding(.leading, -14)
        .frame(minHeight: 50)
    }

    private func pick(_ flag: String) {
        guard round.picked.count == i, !round.isLost, Date.now.timeIntervalSince(asked) > PairRound.glimpse else { return }
        play.pause()
        answered = .now
        round.pick(flag)
        if play.ranOut(after: round.mistakes) { round.runOut() }
        let right = round.questions[i].asked, wrong = flag != right && !round.isLost
        note = round.isLate ? "Time's up." : wrong ? Count.penalty(play.relay).trimmingCharacters(in: .whitespaces) : ""
        if play.relay == nil { progress.ran(round.streak) }
        // It is saved at once, whatever becomes of the page, and shown when the reader has seen how to tell the last pair apart.
        if round.isLost {
            play.lose(round, pause: nil, stamps: play.relay == nil ? progress.news : [])
            if play.relay == nil { progress.sawNews() }
        } else if round.isOver {
            play.win(round, last: right, pause: nil, progress) { progress.record(pairs: $0) }
        }
    }

    private func next() {
        guard picked != nil else { return }
        guard !round.isLost, !round.isOver else { return play.show() }
        withAnimation(still ? nil : .easeIn(duration: 0.18)) { i += 1 }
        asked = .now
        note = ""
        play.resume()
    }

    private func restart() {
        play.again {
            progress.sawNews()
            round = PairRound()
            (i, note, asked) = (0, "", max(.now, Passage.clears))
        }
    }
}

/// A running stitch that is drawn out while there is time to read.
private struct TipThread: View {
    let time: Double
    @State private var left: CGFloat = 1

    var body: some View {
        Path {
            $0.move(to: CGPoint(x: 0, y: 1))
            $0.addLine(to: CGPoint(x: 116, y: 1))
        }
        .trim(from: 0, to: left)
        .stroke(Theme.haze, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        .accessibilityHidden(true)
        .onAppear { withAnimation(.linear(duration: time)) { left = 0 } }
    }
}

/// A pair of flags. Two figures raise them, and either can be picked before they are up.
private struct Suspects: View {
    let flags: [String], asked: String, picked: String?
    let pick: (String) -> Void
    @Environment(\.horizontalSizeClass) private var width
    @State private var raising: Raising.Stage = UIAccessibility.isReduceMotionEnabled ? .done : .hauling

    /// Where the flags belong.
    private struct Places: PreferenceKey {
        static let defaultValue: [Anchor<CGRect>] = []
        static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
    }

    var body: some View {
        VStack(spacing: 20) {
            ForEach(flags, id: \.self) { code in
                Button {
                    pick(code)
                } label: {
                    VStack(spacing: 8) {
                        FlagCanvas(drawing: Atlas.shared.drawing(code))
                            .frame(maxHeight: width == .regular ? 290 : 200)
                            .anchorPreference(key: Places.self, value: .bounds) { [$0] }
                            .opacity(raising == .hauling ? 0 : picked == nil || code == asked ? 1 : 0.35)
                        HStack(spacing: 6) {
                            if picked != nil {
                                Image(systemName: code == asked ? "checkmark" : "xmark").accessibilityHidden(true)
                                Text(Atlas.shared[code].spokenName)
                            }
                        }
                        .font(.headline)
                        .foregroundStyle(code == asked ? Theme.right : Theme.haze)
                        .frame(height: 22)
                    }
                    .contentShape(.rect)  // it can be picked before it is up
                }
                .buttonStyle(.plain)
                .allowsHitTesting(picked == nil)  // .disabled would wash out the right answer
                .accessibilityLabel(picked == nil ? FlagWords.describe(code) : Atlas.shared[code].spokenName)
            }
        }
        .sensoryFeedback(trigger: picked) { _, new in new == nil ? nil : new == asked ? .success : .error }
        .overlayPreferenceValue(Places.self) { places in
            GeometryReader { room in
                if raising != .done, places.count == 2 { figures(room, places.map { room[$0] }) }
            }
            .allowsHitTesting(false)
        }
        .onChange(of: picked) { withAnimation(.easeOut(duration: 0.2)) { raising = .done } }
        .task {
            // Nobody waits long for a painting.
            try? await Task.sleep(for: .seconds(max(0, Passage.clears.timeIntervalSinceNow) + Figure.dried(second: true) + 1))
            raising = .done
        }
    }

    /// They have as much room as there is from one flag to the next. The picture is larger than the flags, for the poles and for the ribbons
    /// that trail behind the figures.
    private func figures(_ room: GeometryProxy, _ places: [CGRect]) -> some View {
        let side = min(max(room.frame(in: .global).minX, 0), 160), tall = places[1].midY - places[0].midY, over: CGFloat = 60
        let men = zip(flags, places).map { code, flag in
            Raising.Man(
                code: code, cell: CGRect(x: side, y: over + flag.midY - tall / 2, width: room.size.width, height: tall),
                flag: flag.offsetBy(dx: side, dy: over))
        }
        return Raising(men: men) { stage in
            withAnimation(.easeOut(duration: 0.2)) { if raising != .done { raising = stage } }
        }
        .frame(width: room.size.width + 2 * side, height: room.size.height + 2 * over)
        .offset(x: -side, y: -over)
    }
}
