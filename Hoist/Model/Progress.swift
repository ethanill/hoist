import Foundation
import Observation

enum Difficulty: Int, CaseIterable, Identifiable, Codable {
    // Best scores are saved under these numbers. 6, 15 and 50 belonged to levels with other rules, so leave them unused.
    case easy = 1, medium, hard
    var id: Int { rawValue }
    var count: Int { self == .easy ? 10 : 25 }
    var name: String {
        switch self {
        case .easy: "Easy";
        case .medium: "Medium";
        case .hard: "Hard"
        }
    }
    /// The stamp that shows its best time.
    var stamp: String { name.lowercased() }
}

struct Score: Codable, Equatable {
    var seconds: Double
    var mistakes: Int
    /// Each mistake costs ten seconds, so guessing is never the fast way through.
    var total: Double { seconds + Double(mistakes) * Self.cost }
    static let cost = 10.0
}

extension Double {
    /// 83.4 becomes "1:23".
    var clock: String { let s = Int(self); return "\(s / 60):" + String(format: "%02d", s % 60) }
}

/// Everything the app remembers between launches.
@Observable
final class Progress {
    private struct Saved: Codable {
        var painted: Set<String> = []
        var boxes: [String: Int] = [:]
        var best: [Int: Score] = [:]
        var designs: [Recipe] = []
        /// Each stamp in the passport, with the day it was earned as "2026-12-26". Empty for one earned before days were kept.
        var stamps: [String: String] = [:]
        /// Stamps that have not been seen in the passport yet.
        var fresh: [String] = []
        /// The levels of Flaggle that have been finished without a mistake, whether or not that was the best time.
        var flawless: Set<Int> = []
        /// The best score on each map of Orienteering, and the maps that have been finished without a mistake.
        var routes: [String: Score] = [:]
        var cleanRoutes: Set<String> = []
        /// The best score in False Flag, and whether it has been finished without a mistake.
        var pairs: Score?
        var cleanPairs = false
        /// The best score in The Gauntlet.
        var gauntlet: Score?

        init() {}

        /// Read a part at a time. One that is damaged, or that an older version did not save, starts again without taking the rest with it.
        init(from decoder: Decoder) throws {
            let parts = try decoder.container(keyedBy: CodingKeys.self)
            func read<T: Decodable>(_ key: CodingKeys, _ part: inout T) {
                if let saved = try? parts.decode(T.self, forKey: key) { part = saved }
            }
            read(.painted, &painted)
            read(.boxes, &boxes)
            read(.best, &best)
            read(.designs, &designs)
            read(.stamps, &stamps)
            read(.fresh, &fresh)
            read(.flawless, &flawless)
            read(.routes, &routes)
            read(.cleanRoutes, &cleanRoutes)
            read(.cleanPairs, &cleanPairs)
            pairs = try? parts.decode(Score.self, forKey: .pairs)
            gauntlet = try? parts.decode(Score.self, forKey: .gauntlet)
        }
    }

    private static let key = "progress"
    private let store: UserDefaults
    private var saved: Saved { didSet { store.set(try? JSONEncoder().encode(saved), forKey: Self.key) } }

    init(store: UserDefaults = .standard) {
        self.store = store
        saved = store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        // The top prize was once for finishing Flaggle on Hard. It is for The Gauntlet now, and has to be won there.
        if saved.gauntlet == nil, stamps[Stamp.prize] != nil || freshStamps.contains(Stamp.prize) {
            var s = saved
            s.stamps[Stamp.prize] = nil
            s.fresh.removeAll { $0 == Stamp.prize }
            saved = s
        }
        // What was done before there was a passport, or a stamp for it, counts too, but nobody knows the day.
        let due = Stamp.due(done).filter { stamps[$0] == nil }
        if !due.isEmpty {
            var s = saved
            for id in due { s.stamps[id] = "" }
            s.fresh += due
            saved = s
        }
    }

    // Coloured from memory, without peeking.
    var painted: Set<String> { saved.painted }
    func markPainted(_ code: String) { saved.painted.insert(code); stampWhatIsDue() }

    // Flashcards: box 0 is new or missed. Each right answer moves a card up one, and box 3 is known.
    static let knownBox = 3
    func box(_ code: String) -> Int { saved.boxes[code] ?? 0 }
    var learningCount: Int { saved.boxes.values.filter { (1..<Self.knownBox).contains($0) }.count }
    var knownCount: Int { saved.boxes.values.filter { $0 >= Self.knownBox }.count }
    func answer(_ code: String, knew: Bool) {
        saved.boxes[code] = knew ? min(Self.knownBox, box(code) + 1) : 0
        stampWhatIsDue()
    }

    // Flaggle
    func best(_ d: Difficulty) -> Score? { saved.best[d.rawValue] }
    /// A best time without a mistake counts too, as only that was saved at first.
    func flawless(_ d: Difficulty) -> Bool { saved.flawless.contains(d.rawValue) || best(d)?.mistakes == 0 }
    /// Returns true when this is a new best.
    @discardableResult
    func record(_ score: Score, _ d: Difficulty) -> Bool {
        let old = saved.best[d.rawValue], isBest = old.map { score.total < $0.total } ?? true
        // Before a new best takes the place of the old one, which may have been the flawless round.
        if score.mistakes == 0 || flawless(d) { saved.flawless.insert(d.rawValue) }
        if isBest { saved.best[d.rawValue] = score }
        var now = done
        now.round = (d, score)
        // The stamp of a level shows the best time, so a better one is stamped again, for the reader to see.
        stampWhatIsDue(now, again: isBest && old != nil ? [d.stamp] : [])
        return isBest
    }

    // Orienteering
    func best(_ r: Region) -> Score? { saved.routes[r.id] }
    func flawless(_ r: Region) -> Bool { saved.cleanRoutes.contains(r.id) }
    /// Returns true when this is a new best.
    @discardableResult
    func record(_ score: Score, _ r: Region) -> Bool {
        let old = best(r), isBest = old.map { score.total < $0.total } ?? true
        if score.mistakes == 0 { saved.cleanRoutes.insert(r.id) }
        if isBest { saved.routes[r.id] = score }
        // The stamp of a map shows the best time, as that of a level does.
        stampWhatIsDue(again: isBest && old != nil ? [r.id] : [])
        return isBest
    }

    // False Flag
    var pairs: Score? { saved.pairs }
    var flawlessPairs: Bool { saved.cleanPairs }
    /// Returns true when this is a new best.
    @discardableResult
    func record(pairs score: Score) -> Bool {
        let old = saved.pairs, isBest = old.map { score.total < $0.total } ?? true
        if score.mistakes == 0 { saved.cleanPairs = true }
        if isBest { saved.pairs = score }
        var now = done
        now.finished = score
        // Its stamp shows the best time, as that of a level does.
        stampWhatIsDue(now, again: isBest && old != nil ? [Stamp.spotter] : [])
        return isBest
    }
    /// Call after every answer, as some stamps are for what happens on the way.
    func spotted(_ round: PairRound) {
        var now = done
        now.spotting = .init(run: round.streak, pair: Set(round.questions[round.picked.count - 1].flags), mistakes: round.mistakes)
        stampWhatIsDue(now)
    }

    // The Gauntlet
    var gauntlet: Score? { saved.gauntlet }
    /// What is still to be done before it opens, or nil once it is open.
    var gauntletLocked: String? { Gauntlet.locked(hard: best(.hard) != nil, maps: saved.routes.count) }
    /// What goes over its patch: a padlock until it is open, and a ribbon once it has been finished.
    var gauntletBadge: String? { gauntletLocked != nil ? "padlock" : gauntlet != nil ? "cleared" : nil }
    /// Returns true when this is a new best.
    @discardableResult
    func record(gauntlet score: Score) -> Bool {
        let old = saved.gauntlet, isBest = old.map { score.total < $0.total } ?? true
        if isBest { saved.gauntlet = score }
        // Its stamp shows the best time, as that of a level does.
        stampWhatIsDue(again: isBest && old != nil ? [Stamp.prize] : [])
        return isBest
    }

    // Generator
    var designs: [Recipe] { saved.designs }
    func save(_ r: Recipe) { if !saved.designs.contains(r) { saved.designs.insert(r, at: 0); stampWhatIsDue() } }
    func remove(_ r: Recipe) { saved.designs.removeAll { $0 == r } }

    // The passport
    var done: Stamp.Done {
        Stamp.Done(
            painted: saved.painted, known: knownCount, designs: saved.designs.count,
            best: Dictionary(uniqueKeysWithValues: Difficulty.allCases.compactMap { d in best(d).map { (d, $0) } }),
            routes: Set(saved.routes.keys), cleanRoutes: saved.cleanRoutes, pairs: pairs, cleanPairs: flawlessPairs,
            gauntlet: gauntlet != nil)
    }
    /// The time to go on a stamp, if it is one that shows a best time.
    func best(_ s: Stamp) -> Score? {
        switch s.id {
        case Stamp.prize: gauntlet
        case Stamp.spotter: pairs
        default: Difficulty.allCases.first { $0.stamp == s.id }.flatMap { best($0) } ?? saved.routes[s.id]
        }
    }
    /// The day each stamp was earned. See `Saved.stamps`.
    var stamps: [String: String] { saved.stamps }
    var freshStamps: [String] { saved.fresh }
    /// Stamps earned a moment ago, or stamped again with a better time, to tell the reader about.
    private(set) var news: [String] = []

    func sawPassport() { if !freshStamps.isEmpty { saved.fresh = [] }; news = [] }
    func sawNews() { news = [] }
    /// `again` are stamps the reader has already, which are stamped anew.
    private func stampWhatIsDue(_ now: Stamp.Done? = nil, again: [String] = []) {
        let new = again + Stamp.due(now ?? done).filter { stamps[$0] == nil }
        guard !new.isEmpty else { return }
        put(new)
        news += new
    }

    private func put(_ ids: [String]) {
        var s = saved
        let day = Date.now.formatted(.iso8601.year().month().day())
        for id in ids {
            s.stamps[id] = day
            if !s.fresh.contains(id) { s.fresh.append(id) }
        }
        saved = s
    }
}
