import Foundation

extension Difficulty {
    /// The flags a round is dealt from, most populous first. It takes the same number from each group, so the 25 small
    /// groups of the medium level spread a round over the whole range.
    func groups(of countries: [Country]) -> [[String]] {
        let ranked = countries.sorted { ($1.population, $0.code) < ($0.population, $1.code) }.map(\.code)
        switch self {
        case .easy: return [Array(ranked.prefix((ranked.count + 1) / 2))]
        case .medium:
            let most = (ranked.count * 3 + 3) / 4
            return (0..<count).map { Array(ranked[$0 * most / count..<($0 + 1) * most / count]) }
        case .hard: return [ranked.suffix(50)]
        }
    }

    /// How many mistakes end a round early, so that guessing at everything gets nowhere.
    var limit: Int { self == .easy ? 5 : 10 }

    /// Where the flags come from, for the reader.
    var note: String {
        switch self {
        case .easy, .hard: "Picked at random from \(pool)"
        case .medium: "Spread evenly across \(pool)"
        }
    }
    var pool: String {
        switch self {
        case .easy: "the 99 most populous countries"
        case .medium: "the 148 most populous countries"
        case .hard: "the 50 least populous countries"
        }
    }
}

/// What any round against the clock can say of itself, whichever game it is.
protocol GameRound {
    /// How many flags there are to get right, how many have been so far, and how many mistakes that took.
    var size: Int { get }
    var got: Int { get }
    var mistakes: Int { get }
    /// It ran out of time, as only a round of The Gauntlet can.
    var isLate: Bool { get }
    var isOver: Bool { get }
    var isLost: Bool { get }
    /// How each flag went.
    var sheet: [FlaggleRound.Marked] { get }
}

/// The rules of one round of Flaggle or Orienteering, with no drawing in it.
struct FlaggleRound: GameRound {
    struct Mixup: Hashable { let name: String, flag: String }

    /// How many mistakes end it.
    let limit: Int
    /// Codes in the order the flags are laid out.
    let flags: [String]
    /// Names still to be placed, from A to Z.
    private(set) var names: [String]
    private(set) var matched: Set<String> = []
    private(set) var mixups: [Mixup] = []
    private(set) var isLate = false

    var size: Int { flags.count }
    var got: Int { matched.count }
    var mistakes: Int { mixups.count }
    var isOver: Bool { names.isEmpty }
    var isLost: Bool { isLate || mistakes >= limit }

    /// `limit` is for a round that is one of several, which share their chances.
    init(_ difficulty: Difficulty, from all: [Country], limit: Int? = nil) {
        var rng = SystemRandomNumberGenerator()
        self.init(difficulty.groups(of: all), count: difficulty.count, limit: limit ?? difficulty.limit, using: &rng)
    }

    init<R: RandomNumberGenerator>(_ difficulty: Difficulty, from all: [Country], using rng: inout R) {
        self.init(difficulty.groups(of: all), count: difficulty.count, limit: difficulty.limit, using: &rng)
    }

    /// A round of Orienteering, on one of its maps. It plays by the rules of an easy round of Flaggle.
    init(_ region: Region, limit: Int? = nil) {
        var rng = SystemRandomNumberGenerator()
        self.init([region.codes], count: Difficulty.easy.count, limit: limit ?? Difficulty.easy.limit, using: &rng)
    }

    private init<R: RandomNumberGenerator>(_ groups: [[String]], count: Int, limit: Int, using rng: inout R) {
        self.limit = limit
        var picked: [String] = []
        for (i, group) in groups.enumerated() {
            let enough = count * (i + 1) / groups.count
            for code in group.shuffled(using: &rng) where picked.count < enough {
                let clash = LookAlike.twins.contains { $0.contains(code) && !$0.isDisjoint(with: picked) }
                if !clash { picked.append(code) }
            }
        }
        flags = picked.shuffled(using: &rng)
        names = Self.aToZ(picked.map { Atlas.shared[$0] })
    }

    /// In the order a reader would look for them: by the name as it is shown, accents aside.
    static func aToZ(_ countries: [Country]) -> [String] {
        countries.map { (plain: $0.spokenName.folding(options: .diacriticInsensitive, locale: nil).lowercased(), code: $0.code) }
            .sorted { $0.plain.unicodeScalars.lexicographicallyPrecedes($1.plain.unicodeScalars) }
            .map(\.code)
    }

    mutating func runOut() { isLate = true }

    /// Tries a name on a flag. A wrong try is remembered so it can be shown at the end.
    mutating func place(_ name: String, on flag: String) -> Bool {
        guard !isLost, names.contains(name), !matched.contains(flag) else { return false }
        guard name == flag else {
            mixups.append(Mixup(name: name, flag: flag))
            return false
        }
        matched.insert(flag)
        names.removeAll { $0 == name }
        return true
    }

    enum Mark { case right, mixed, missed }

    struct Marked: Equatable {
        let flag: String
        let mark: Mark
        /// The wrong names that were tried on it, in order.
        let said: [String]
    }

    /// How each flag went, in the order they were laid out.
    var sheet: [Marked] {
        flags.map { flag in
            let said = mixups.filter { $0.flag == flag }.reduce(into: [String]()) { if !$0.contains($1.name) { $0.append($1.name) } }
            return Marked(flag: flag, mark: said.isEmpty ? (matched.contains(flag) ? .right : .missed) : .mixed, said: said)
        }
    }
}
