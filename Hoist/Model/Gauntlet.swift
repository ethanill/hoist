import Foundation

/// The Gauntlet: Flaggle on Hard, a map of Orienteering and ten False Flags, one after another, with one clock and one lot of chances.
/// No drawing in it. `web/js/round.js` has a copy, and the web tests compare the two.
struct Gauntlet {
    enum Leg: Int, CaseIterable, Identifiable {
        case flaggle, map, pairs
        var id: Int { rawValue }
        var number: String { ["one", "two", "three"][rawValue] }
    }

    /// How many mistakes end it, over all three rounds.
    static let chances = 10
    /// How many flags there are to get right in all of it: 25, 10 and 10.
    static let flags = Difficulty.hard.count + Difficulty.easy.count + PairRound.count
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
    /// One round that is over: how each flag went, how many were got in the end, and how many mistakes that took.
    struct Ended {
        let sheet: [FlaggleRound.Marked], got: Int, mistakes: Int

        init(sheet: [FlaggleRound.Marked], got: Int, mistakes: Int) { (self.sheet, self.got, self.mistakes) = (sheet, got, mistakes) }
        init(_ r: FlaggleRound) { self.init(sheet: r.sheet, got: r.matched.count, mistakes: r.mistakes) }
        init(_ r: PairRound) { self.init(sheet: r.sheet, got: r.got, mistakes: r.mistakes) }
    }
    private(set) var rounds: [Ended] = []
    /// What the clock says. It runs on from round to round, and stops between them.
    private(set) var seconds = 0.0

    init(on region: Region = Region.all.randomElement()!) { self.region = region }

    var mistakes: Int { rounds.map(\.mistakes).reduce(0, +) }
    var got: Int { rounds.map(\.got).reduce(0, +) }
    var left: Int { max(0, Self.chances - mistakes) }
    var isLost: Bool { left == 0 }
    /// The round to play next. There is none after the last, or once the chances have run out.
    var next: Leg? { isLost ? nil : Leg(rawValue: rounds.count) }
    /// The round it ended in, or that has just been finished.
    var last: Leg? { Leg(rawValue: rounds.count - 1) }
    /// Only for all three rounds.
    var score: Score? { !isLost && rounds.count == Leg.allCases.count ? Score(seconds: seconds, mistakes: mistakes) : nil }

    mutating func end(_ round: Ended, at seconds: Double) {
        guard next != nil else { return }
        rounds.append(round)
        self.seconds = seconds
    }
}

/// Ten of the closest look-alikes, one pair at a time: two flags and one name.
struct PairRound {
    static let count = 10

    struct Question: Equatable {
        /// The two flags in the order they are shown, and whose is asked for.
        let flags: [String], asked: String
    }

    let questions: [Question]
    let limit: Int
    /// The flag that was picked for each question so far.
    private(set) var picked: [String] = []

    var mistakes: Int { zip(questions, picked).count { $0.asked != $1 } }
    var isLost: Bool { mistakes >= limit }
    var isOver: Bool { picked.count == questions.count }
    var got: Int { picked.count - mistakes }

    init(limit: Int) {
        var rng = SystemRandomNumberGenerator()
        self.init(limit: limit, using: &rng)
    }

    init<R: RandomNumberGenerator>(limit: Int, using rng: inout R) {
        self.limit = limit
        var all: [Question] = []
        // Some flags are in more than one pair, but nobody's is asked for twice.
        for p in LookAlike.close.shuffled(using: &rng) where all.count < Self.count {
            let fresh = [p.a, p.b].filter { c in !all.contains { $0.asked == c } }
            if let asked = fresh.randomElement(using: &rng) { all.append(Question(flags: [p.a, p.b].shuffled(using: &rng), asked: asked)) }
        }
        questions = all
    }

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
