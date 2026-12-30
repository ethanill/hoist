import Foundation

/// The Gauntlet: Flaggle on Hard, a map of Orienteering and ten False Flags, one after another, each against the clock, with one
/// lot of chances. No drawing in it. `web/js/round.js` has a copy, and the web tests compare the two.
struct Gauntlet {
    enum Leg: Int, CaseIterable, Identifiable {
        case flaggle, map, pairs
        var id: Int { rawValue }
        var number: String { ["one", "two", "three"][rawValue] }
        /// How many seconds it lasts.
        var time: Double { [300, 120, 90][rawValue] }
    }

    /// How many mistakes end it, over all three rounds.
    static let chances = 10
    /// How many flags there are to get right in all of it: 25, 10 and 10.
    static let flags = Difficulty.hard.count + Difficulty.easy.count + PairRound.few
    /// How many maps have to be finished before it opens: half of them. Flaggle on Hard has to be finished as well.
    static let maps = (Region.all.count + 1) / 2

    /// What is still to be done before it opens, or nil once it is open.
    static func locked(hard: Bool, maps done: Int) -> String? {
        let left = max(0, maps - done), some = "\(left)\(done == 0 ? "" : " more") Orienteering \(left == 1 ? "map" : "maps")"
        switch (hard, left) {
        case (true, 0): return nil
        case (true, _): return "Locked. Finish \(some) to open it."
        case (false, 0): return "Locked. Finish Flaggle on Hard to open it."
        case (false, _): return "Locked. Finish Flaggle on Hard and \(some)."
        }
    }

    /// Any map, whether or not it has been finished before.
    let region: Region
    /// One round that is over: how each flag went, how many were got in the end, how many mistakes that took and whether it ran out of time.
    struct Ended {
        let sheet: [FlaggleRound.Marked], got: Int, mistakes: Int
        var isLate = false

        init(sheet: [FlaggleRound.Marked], got: Int, mistakes: Int, isLate: Bool = false) {
            (self.sheet, self.got, self.mistakes, self.isLate) = (sheet, got, mistakes, isLate)
        }
        init(_ r: some GameRound) { self.init(sheet: r.sheet, got: r.got, mistakes: r.mistakes, isLate: r.isLate) }
    }
    private(set) var rounds: [Ended] = []
    /// How long the rounds so far have taken.
    private(set) var seconds = 0.0

    init(on region: Region = Region.all.randomElement()!) { self.region = region }

    var mistakes: Int { rounds.map(\.mistakes).reduce(0, +) }
    var got: Int { rounds.map(\.got).reduce(0, +) }
    var left: Int { max(0, Self.chances - mistakes) }
    var isLate: Bool { rounds.contains(where: \.isLate) }
    var isLost: Bool { left == 0 || isLate }
    /// The round to play next. There is none after the last, or once the chances or the time have run out.
    var next: Leg? { isLost ? nil : Leg(rawValue: rounds.count) }
    /// The round it ended in, or that has just been finished.
    var last: Leg? { Leg(rawValue: rounds.count - 1) }
    /// Only for all three rounds.
    var score: Score? { !isLost && rounds.count == Leg.allCases.count ? Score(seconds: seconds, mistakes: mistakes) : nil }

    mutating func end(_ round: Ended, at seconds: Double) {
        guard next != nil else { return }
        rounds.append(round)
        self.seconds += seconds
    }
}

/// A round of False Flag. Look-alikes, one pair at a time: two flags and one name. All of them, or only a few of the closest, for The
/// Gauntlet.
struct PairRound: GameRound {
    static let few = 10
    /// How many mistakes end a full round. As a coin would get half of the pairs right, guessing is no way through on so many.
    static let limit = 10
    /// How long a tip is on show before the next pair, in seconds: longer after a mistake, when there is something to learn from it.
    static let rest = (right: 2.5, wrong: 5.0)
    /// How long it takes to see a new pair at all. Until then nothing is picked, as it would be with one tap too many on the last.
    static let glimpse = 0.35

    struct Question: Equatable {
        /// The two flags in the order they are shown, and whose is asked for.
        let flags: [String], asked: String
    }

    let questions: [Question]
    let limit: Int
    /// The flag that was picked for each question so far.
    private(set) var picked: [String] = []
    private(set) var isLate = false

    var size: Int { questions.count }
    var mistakes: Int { zip(questions, picked).count { $0.asked != $1 } }
    var isLost: Bool { isLate || mistakes >= limit }
    var isOver: Bool { picked.count == questions.count }
    var got: Int { picked.count - mistakes }
    /// How many were right since the last mistake.
    var streak: Int { zip(questions, picked).reversed().prefix { $0.asked == $1 }.count }

    init(limit: Int = Self.limit, closest: Bool = false) {
        self.limit = limit
        let from = closest ? LookAlike.close : LookAlike.all, count = closest ? Self.few : from.count
        var all: [Question] = []
        // Some flags are in more than one pair, but nobody's is asked for twice. A deal that leaves a pair with nobody to ask for is dealt
        // again.
        while all.count < count {
            all = []
            for p in from.shuffled() where all.count < count {
                let fresh = [p.a, p.b].filter { c in !all.contains { $0.asked == c } }
                if let asked = fresh.randomElement() { all.append(Question(flags: [p.a, p.b].shuffled(), asked: asked)) }
            }
        }
        questions = all
    }

    mutating func runOut() { isLate = true }

    /// Answers the next question.
    mutating func pick(_ flag: String) {
        guard !isLost, !isOver, questions[picked.count].flags.contains(flag) else { return }
        picked.append(flag)
    }

    /// How each question went, marked against the flag that was asked for.
    var sheet: [FlaggleRound.Marked] {
        questions.enumerated().map { i, q in
            guard i < picked.count else { return .init(flag: q.asked, mark: .missed, said: []) }
            return .init(flag: q.asked, mark: picked[i] == q.asked ? .right : .mixed, said: picked[i] == q.asked ? [] : [picked[i]])
        }
    }
}
