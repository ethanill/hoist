import SwiftUI

/// What a round needs to know when it is one of several, in The Gauntlet, which share their chances and each have only so long.
struct Relay {
    /// How many seconds it lasts.
    let time: Double
    /// How many chances are left, and how many there were at first.
    let left: Int, of: Int
    let leave: () -> Void
    let done: (Gauntlet.Ended, Double) -> Void

    /// How long it lasts after so many mistakes, each of which takes time off the clock.
    func time(after mistakes: Int) -> Double { time - Double(mistakes) * Score.cost }
}

/// One go at a game against the clock: the clock, and what happens at the end. It may be a round of The Gauntlet, and then that decides what
/// comes next.
@MainActor @Observable
final class Play {
    struct Ending {
        /// There is none for a round that too many mistakes ended.
        var score: Score?
        var isBest = false
        /// Stamps that the round has earned, and whether it opened The Gauntlet.
        var stamps: [String] = [], opens = false
    }

    let relay: Relay?
    /// When the round started. It waits until the paint has cleared.
    private(set) var began: Date
    /// What the clock had on it when it last stopped, and when it started again. It has stopped for good when the round is over.
    private(set) var gone = 0.0
    private(set) var since: Date?
    /// Shows the results, for a game that lets the reader ask for them.
    private var reveal: (() -> Void)?
    /// Nil until the results are shown.
    private(set) var ending: Ending?

    init(_ relay: Relay?) {
        self.relay = relay
        began = max(.now, Passage.clears)
        since = began
    }

    func pause() {
        gone += max(0, since.map { Date.now.timeIntervalSince($0) } ?? 0)
        since = nil
    }
    func resume() { if since == nil { since = .now } }

    /// When a round of The Gauntlet runs out of time, after so many mistakes. There is no such moment elsewhere, or while the clock stands
    /// still.
    func deadline(after mistakes: Int) -> Date? {
        guard let relay, let since else { return nil }
        return since.addingTimeInterval(relay.time(after: mistakes) - gone)
    }
    /// Whether it has, by the last mistake.
    func ranOut(after mistakes: Int) -> Bool { relay.map { gone >= $0.time(after: mistakes) } ?? false }

    /// Does the rest after a pause, or without one, when the reader asks for it.
    private func then(after pause: Duration?, _ rest: @escaping () -> Void) {
        guard let pause else { return reveal = rest }
        Task {
            try? await Task.sleep(for: pause)
            rest()
        }
    }
    func show() {
        reveal?()
        reveal = nil
    }

    /// Too many mistakes, or no more time. No score, and no painting either: that is for a round that was won. It may have earned `stamps`
    /// all the same.
    func lose(_ round: some GameRound, pause: Duration? = .milliseconds(900), stamps: [String] = []) {
        self.pause()
        then(after: pause) { [self] in
            if let relay { return relay.done(.init(round), gone) }
            withAnimation { ending = Ending(stamps: stamps) }
        }
    }

    /// It is done. After a pause to see that, the last flag is painted over the page.
    /// `record` saves the score, and says whether it is a new best.
    func win(_ round: some GameRound, last: String, pause: Duration?, _ progress: Progress, record: (Score) -> Bool) {
        self.pause()
        let score = Score(seconds: gone, mistakes: round.mistakes), paint = Passage.Flag.only(.country(last))
        if let relay { return then(after: pause) { Passage.turn(paint) { relay.done(.init(round), score.seconds) } } }
        let shut = progress.gauntletLocked != nil, isBest = record(score)
        let new = Ending(score: score, isBest: isBest, stamps: progress.news, opens: shut && progress.gauntletLocked == nil)
        progress.sawNews()
        then(after: pause) { Passage.turn(paint) { withAnimation { self.ending = new } } }
    }

    /// Paints the way to another round, which `deal` sets out.
    func again(_ deal: @escaping () -> Void) {
        Passage.turn {
            deal()
            self.began = max(.now, Passage.clears)
            (self.gone, self.since) = (0, self.began)
            (self.reveal, self.ending) = (nil, nil)
        }
    }
}

/// A running clock. With no `since` it stands still.
struct GameClock: View {
    /// What it had on it before it last started.
    var before = 0.0
    let since: Date?
    /// In The Gauntlet, how long there is. It counts down from there, and is red for the last half a minute.
    var limit: Double?

    var body: some View {
        // The seconds of a countdown fall so that the last of them ends as it runs out.
        let start = since ?? .now, part = limit.map { ($0 - before).truncatingRemainder(dividingBy: 1) - 1 } ?? 0
        TimelineView(.periodic(from: start.addingTimeInterval(part), by: 1)) { t in
            let gone = before + max(0, since.map { t.date.timeIntervalSince($0) } ?? 0), left = limit.map { max(0, $0 - gone) }
            Text((left.map { ($0 - 0.05).rounded(.up) } ?? gone).clock).font(.title2.weight(.medium)).monospacedDigit()
                .foregroundStyle((left ?? .infinity) <= 30 ? Theme.wrong : Theme.ink)
                .accessibilityLabel(left.map { "\(max(0, $0).rounded(.up).clock) left" } ?? gone.clock)
        }
    }
}

extension GameClock {
    init(_ play: Play, mistakes: Int) { self.init(before: play.gone, since: play.since, limit: play.relay?.time(after: mistakes)) }
}

struct LeaveButton: View {
    let leave: () -> Void

    var body: some View {
        Button(action: leave) { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
            .accessibilityLabel("Leave the game")
    }
}

/// Gives the back button of a page something else to do. Swiping back from the edge is left as it is.
private struct BackButton: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Hook { Hook() }
    func updateUIViewController(_ hook: Hook, context: Context) { hook.action = action }

    final class Hook: UIViewController {
        var action: () -> Void = {}

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            var page: UIViewController = self
            while let up = page.parent, !(up is UINavigationController) { page = up }
            page.navigationItem.backAction = UIAction { [weak self] _ in self?.action() }
        }
    }
}

extension View {
    /// Does something when a round of The Gauntlet runs out of time, unless it is over before then.
    func whenLate(_ deadline: Date?, _ late: @escaping () -> Void) -> some View {
        task(id: deadline) {
            guard let deadline else { return }
            try? await Task.sleep(for: .seconds(deadline.timeIntervalSinceNow))
            if !Task.isCancelled { late() }
        }
    }

    /// Paints the way back from a page of the Games tab, as the way in was. `back` takes it off the path.
    func paintsTheWayBack(keepsTabs: Bool, to back: @escaping () -> Void) -> some View {
        background { BackButton { Passage.turn(keepsTabs: keepsTabs, to: back) } }
    }

    /// Warns before a game is left, as all of it would be lost, and offers to start it again instead. The clock runs on meanwhile, or this
    /// would be a way to stop it and think.
    func warnsBeforeLeaving(
        _ asking: Binding<Bool>, _ title: String = "Leave this round?",
        text: String = "This round will be lost.\nThe clock is still ticking.",
        restart: @escaping () -> Void, leave: @escaping () -> Void
    ) -> some View {
        alert(title, isPresented: asking) {
            Button("Restart", action: restart)
            Button("Leave", role: .destructive, action: leave)
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text(text)
        }
    }
}

/// How numbers of things are said.
enum Count {
    /// What a mistake does to the clock, which runs the other way in The Gauntlet.
    static func penalty(_ relay: Relay?) -> String { " \(relay == nil ? "+" : "\u{2212}")10\u{a0}seconds" }
    static func chances(_ left: Int) -> String { left == 0 ? "No chances left" : left == 1 ? "1 chance left" : "\(left) chances left" }
    static func mistakes(_ n: Int) -> String { n == 0 ? "no mistakes" : n == 1 ? "1 mistake" : "\(n) mistakes" }
}

/// A flag for each mistake that a round will stand, in rows of five: a dove for a chance that is left, and a Jolly Roger for one that is gone.
struct Pips: View {
    let left: Int
    let of: Int
    /// How much larger than in a game.
    var scale: CGFloat = 1

    /// How wide a flag is.
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 16

    var body: some View {
        let wide = size * scale, gap = wide * 0.18
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(stride(from: 0, to: of, by: 5)), id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(row..<min(row + 5, of), id: \.self) { i in
                        ZStack {
                            if i < left {
                                flag(.left).transition(.opacity)
                            } else {
                                flag(.lost).transition(.scale(scale: 2.2).combined(with: .opacity))
                            }
                        }
                        .frame(width: wide, height: wide / 1.5)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.35), value: left)
        .accessibilityHidden(true)
    }

    private func flag(_ f: ChanceFlag) -> some View {
        VectorCanvas(size: ChanceFlag.size, draw: f.draw).overlay { Rectangle().strokeBorder(Theme.ink.opacity(0.3), lineWidth: 0.5) }
    }
}

/// How many more mistakes the round will stand.
struct Chances: View {
    let left: Int
    let of: Int

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(Count.chances(left))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(left <= 2 ? Theme.wrong : Theme.ink)
                .monospacedDigit()
            Pips(left: left, of: of)
        }
        .fixedSize()
        .animation(.easeOut(duration: 0.35), value: left)
    }
}
