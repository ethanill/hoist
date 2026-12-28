import Foundation
import Observation

enum Difficulty: Int, CaseIterable, Identifiable, Codable {
    // Best scores are saved under these numbers. 6, 15 and 50 belonged to levels with other rules, so leave them unused.
    case easy = 1, medium, hard
    var id: Int { rawValue }
    var count: Int { self == .easy ? 10 : 25 }
    var name: String { switch self { case .easy: "Easy"; case .medium: "Medium"; case .hard: "Hard" } }
    /// The stamp that shows its best time.
    var stamp: String { name.lowercased() }
}

struct Score: Codable, Equatable {
    var seconds: Double
    var mistakes: Int
    /// Each mistake costs ten seconds, so guessing is never the fast way through.
    var total: Double { seconds + Double(mistakes) * 10 }
}

/// Everything the app remembers between launches.
@Observable
final class Progress {
    private struct Saved: Codable {
        var painted: Set<String> = []
        var boxes: [String: Int] = [:]
        var best: [Int: Score] = [:]
        var designs: [Recipe] = []
        // Anything added since the first version has to be optional, or progress saved without it could not be read.
        /// Each stamp in the passport, with the day it was earned as "2026-12-26". Empty for one earned before days were kept.
        var stamps: [String: String]?
        /// Stamps that have not been seen in the passport yet.
        var fresh: [String]?
        /// The levels of Flaggle that have been finished without a mistake, whether or not that was the best time.
        var flawless: Set<Int>?
        /// The best score on each map of Orienteering, and the maps that have been finished without a mistake.
        var routes: [String: Score]?
        var cleanRoutes: Set<String>?
    }

    private static let key = "progress"
    private let store: UserDefaults
    private var saved: Saved { didSet { store.set(try? JSONEncoder().encode(saved), forKey: Self.key) } }

    init(store: UserDefaults = .standard) {
        self.store = store
        saved = store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        // What was done before there was a passport, or a stamp for it, counts too, but nobody knows the day.
        let due = Stamp.due(done).filter { stamps[$0] == nil }
        if saved.stamps == nil || !due.isEmpty {
            var s = saved
            s.stamps = stamps.merging(due.map { ($0, "") }) { old, _ in old }
            s.fresh = freshStamps + due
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
    func flawless(_ d: Difficulty) -> Bool { saved.flawless?.contains(d.rawValue) == true || best(d)?.mistakes == 0 }
    /// Returns true when this is a new best.
    @discardableResult
    func record(_ score: Score, _ d: Difficulty) -> Bool {
        let old = saved.best[d.rawValue], isBest = old.map { score.total < $0.total } ?? true
        // Before a new best takes the place of the old one, which may have been the flawless round.
        if score.mistakes == 0 || flawless(d) { saved.flawless = (saved.flawless ?? []).union([d.rawValue]) }
        if isBest { saved.best[d.rawValue] = score }
        var now = done
        now.round = (d, score)
        // The stamp of a level shows the best time, so a better one is stamped again, for the reader to see.
        stampWhatIsDue(now, again: isBest && old != nil ? [d.stamp] : [])
        return isBest
    }

    // Orienteering
    func best(_ r: Region) -> Score? { saved.routes?[r.id] }
    func flawless(_ r: Region) -> Bool { saved.cleanRoutes?.contains(r.id) == true }
    /// Returns true when this is a new best.
    @discardableResult
    func record(_ score: Score, _ r: Region) -> Bool {
        let isBest = best(r).map { score.total < $0.total } ?? true
        var s = saved
        if score.mistakes == 0 { s.cleanRoutes = (s.cleanRoutes ?? []).union([r.id]) }
        let again = isBest && best(r) != nil
        if isBest { s.routes = (s.routes ?? [:]).merging([r.id: score]) { $1 } }
        saved = s
        // The stamp of a map shows the best time, as that of a level does.
        stampWhatIsDue(again: again ? [r.id] : [])
        return isBest
    }

    // Generator
    var designs: [Recipe] { saved.designs }
    func save(_ r: Recipe) { if !saved.designs.contains(r) { saved.designs.insert(r, at: 0); stampWhatIsDue() } }
    func remove(_ r: Recipe) { saved.designs.removeAll { $0 == r } }

    // The passport
    var done: Stamp.Done {
        Stamp.Done(painted: saved.painted, known: knownCount, designs: saved.designs.count,
                   best: Dictionary(uniqueKeysWithValues: Difficulty.allCases.compactMap { d in best(d).map { (d, $0) } }), routes: Set((saved.routes ?? [:]).keys), cleanRoutes: saved.cleanRoutes ?? [])
    }
    /// The time to go on a stamp, if it is one that shows a best time.
    func best(_ s: Stamp) -> Score? { Difficulty.allCases.first { $0.stamp == s.id }.flatMap { best($0) } ?? saved.routes?[s.id] }
    /// The day each stamp was earned. See `Saved.stamps`.
    var stamps: [String: String] { saved.stamps ?? [:] }
    var freshStamps: [String] { saved.fresh ?? [] }
    /// Stamps earned a moment ago, or stamped again with a better time, to tell the reader about.
    private(set) var news: [String] = []

    func sawPassport() { if !freshStamps.isEmpty { saved.fresh = [] }; news = [] }
    func sawNews() { news = [] }
    /// Look-alikes told apart since the last miss.
    func ran(_ run: Int) { var now = done; now.run = run; stampWhatIsDue(now) }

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
            s.stamps = (s.stamps ?? [:]).merging([id: day]) { $1 }
            if s.fresh?.contains(id) != true { s.fresh = (s.fresh ?? []) + [id] }
        }
        saved = s
    }
}
