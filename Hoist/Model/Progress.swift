import Foundation
import Observation

enum Difficulty: Int, CaseIterable, Identifiable, Codable {
    // Best scores are saved under these numbers. 6, 15 and 50 belonged to levels with other rules, so leave them unused.
    case easy = 1, medium, hard
    var id: Int { rawValue }
    var count: Int { self == .easy ? 10 : 25 }
    var name: String { switch self { case .easy: "Easy"; case .medium: "Medium"; case .hard: "Hard" } }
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
    }

    private static let key = "progress"
    private let store: UserDefaults
    private var saved: Saved { didSet { store.set(try? JSONEncoder().encode(saved), forKey: Self.key) } }

    init(store: UserDefaults = .standard) {
        self.store = store
        saved = store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    // Coloured from memory, without peeking.
    var painted: Set<String> { saved.painted }
    func markPainted(_ code: String) { saved.painted.insert(code) }

    // Flashcards: box 0 is new or missed. Each right answer moves a card up one, and box 3 is known.
    static let knownBox = 3
    func box(_ code: String) -> Int { saved.boxes[code] ?? 0 }
    var learningCount: Int { saved.boxes.values.filter { (1..<Self.knownBox).contains($0) }.count }
    var knownCount: Int { saved.boxes.values.filter { $0 >= Self.knownBox }.count }
    func answer(_ code: String, knew: Bool) {
        saved.boxes[code] = knew ? min(Self.knownBox, box(code) + 1) : 0
    }

    // Flaggle
    func best(_ d: Difficulty) -> Score? { saved.best[d.rawValue] }
    /// Returns true when this is a new best.
    @discardableResult
    func record(_ score: Score, _ d: Difficulty) -> Bool {
        if let old = saved.best[d.rawValue], old.total <= score.total { return false }
        saved.best[d.rawValue] = score
        return true
    }

    // Generator
    var designs: [Recipe] { saved.designs }
    func save(_ r: Recipe) { if !saved.designs.contains(r) { saved.designs.insert(r, at: 0) } }
    func remove(_ r: Recipe) { saved.designs.removeAll { $0 == r } }
}
