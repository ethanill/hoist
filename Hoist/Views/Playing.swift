import SwiftUI

/// What a round needs to know when it is one of several, which share a clock and their chances.
struct Relay {
    /// What the clock says as it begins.
    let seconds: Double
    /// How many chances are left, and how many there were at first.
    let left: Int, of: Int
    let leave: () -> Void
    let done: (Gauntlet.Ended, Double) -> Void
}

/// One go at Flaggle or Orienteering: the clock, and what happens at the end. It may be a round of The Gauntlet, and then that decides
/// what comes next.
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
    /// When the clock started. It waits until the paint has cleared.
    private(set) var since = max(.now, Passage.clears)
    /// Nil until the round is over.
    private(set) var ending: Ending?

    init(_ relay: Relay?) { self.relay = relay }

    /// What the clock had on it to begin with.
    var before: Double { relay?.seconds ?? 0 }
    private var seconds: Double { before + Date.now.timeIntervalSince(since) }

    /// Too many mistakes. No score, and no painting either: that is for a round that was won.
    func lose(_ round: FlaggleRound) {
        let seconds = seconds
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            if let relay { return relay.done(.init(round), seconds) }
            withAnimation { ending = Ending() }
        }
    }

    /// Every flag is in its place. After a pause to see that, the last of them is painted over the page.
    /// `record` saves the score, and says whether it is a new best.
    func win(_ round: FlaggleRound, last: String, pause: Duration, _ progress: Progress, record: (Score) -> Bool) {
        let score = Score(seconds: seconds, mistakes: round.mistakes), paint = Passage.Flag.only(.country(last))
        if let relay {
            Task {
                try? await Task.sleep(for: pause)
                Passage.turn(paint) { relay.done(.init(round), score.seconds) }
            }
            return
        }
        let shut = progress.gauntletLocked != nil, isBest = record(score)
        let new = Ending(score: score, isBest: isBest, stamps: progress.news, opens: shut && progress.gauntletLocked == nil)
        progress.sawNews()
        Task {
            try? await Task.sleep(for: pause)
            Passage.turn(paint) { withAnimation { self.ending = new } }
        }
    }

    /// Paints the way to another round, which `deal` sets out.
    func again(_ deal: @escaping () -> Void) {
        Passage.turn {
            deal()
            self.since = max(.now, Passage.clears)
            self.ending = nil
        }
    }
}

/// A running clock. With no `since` it stands still.
struct GameClock: View {
    /// What it had on it before it last started.
    var before = 0.0
    let since: Date?

    var body: some View {
        TimelineView(.periodic(from: since ?? .now, by: 1)) { t in
            Text((before + max(0, since.map { t.date.timeIntervalSince($0) } ?? 0)).clock).font(.title2.weight(.medium)).monospacedDigit()
        }
    }
}

struct LeaveButton: View {
    let leave: () -> Void

    var body: some View {
        Button(action: leave) { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
            .accessibilityLabel("Leave the game")
    }
}

/// How numbers of things are said.
enum Count {
    static func chances(_ left: Int) -> String { left == 0 ? "No chances left" : left == 1 ? "1 chance left" : "\(left) chances left" }
    static func mistakes(_ n: Int) -> String { n == 0 ? "no mistakes" : n == 1 ? "1 mistake" : "\(n) mistakes" }
}

/// A dot for each mistake that a round will stand. Those that are gone turn into crosses.
struct Pips: View {
    let left: Int
    let of: Int
    /// How much larger than in a game.
    var scale: CGFloat = 1

    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 8

    var body: some View {
        let dot = size * scale
        HStack(spacing: dot / 2) {
            ForEach(0..<of, id: \.self) { i in
                ZStack {
                    if i < left {
                        Circle().fill(Theme.ink).transition(.opacity)
                    } else {
                        Image(systemName: "xmark").font(.system(size: dot * 1.1, weight: .black)).foregroundStyle(Theme.wrong)
                            .transition(.scale(scale: 2.2).combined(with: .opacity))
                    }
                }
                .frame(width: dot, height: dot)
            }
        }
        .animation(.easeOut(duration: 0.35), value: left)
        .accessibilityHidden(true)
    }
}

/// How many more mistakes the round will stand.
struct Chances: View {
    let left: Int
    let of: Int

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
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
