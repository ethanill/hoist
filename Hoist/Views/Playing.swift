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

extension View {
    /// Warns before a game is left, as all of it would be lost, and offers to start it again instead. The clock runs on meanwhile, or this
    /// would be a way to stop it and think.
    func warnsBeforeLeaving(
        _ asking: Binding<Bool>, _ title: String = "Leave this round?",
        _ text: String = "This round will be lost.\nThe clock is still ticking.",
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
