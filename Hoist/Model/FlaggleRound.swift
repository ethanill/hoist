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
            return (0..<count).map { Array(ranked[$0 * most / count ..< ($0 + 1) * most / count]) }
        case .hard: return [ranked.suffix(50)]
        }
    }

    /// Where the flags come from, for the reader.
    var note: String {
        switch self {
        case .easy: "From the more populous half of the world's countries"
        case .medium: "Spread across the most populous three quarters"
        case .hard: "From the 50 least populous countries"
        }
    }
}

/// The rules of one round of Flaggle, with no drawing in it.
struct FlaggleRound {
    struct Mixup: Hashable { let name: String, flag: String }

    let difficulty: Difficulty
    /// Codes in the order the flags are laid out.
    let flags: [String]
    /// Names still to be placed, front of the queue first. Shuffled separately from the flags.
    private(set) var names: [String]
    /// Every name as first dealt, so the tray can keep one size for the whole round.
    let dealt: [String]
    private(set) var matched: Set<String> = []
    private(set) var mixups: [Mixup] = []

    var mistakes: Int { mixups.count }
    var isOver: Bool { names.isEmpty }

    init(_ difficulty: Difficulty, from all: [Country]) {
        var rng = SystemRandomNumberGenerator()
        self.init(difficulty, from: all, using: &rng)
    }

    init<R: RandomNumberGenerator>(_ difficulty: Difficulty, from all: [Country], using rng: inout R) {
        self.difficulty = difficulty
        var picked: [String] = []
        let groups = difficulty.groups(of: all)
        for (i, group) in groups.enumerated() {
            let enough = difficulty.count * (i + 1) / groups.count
            for code in group.shuffled(using: &rng) where picked.count < enough {
                let clash = LookAlike.twins.contains { $0.contains(code) && !$0.isDisjoint(with: picked) }
                if !clash { picked.append(code) }
            }
        }
        flags = picked.shuffled(using: &rng)
        dealt = picked.shuffled(using: &rng)
        names = dealt
    }

    /// Tries a name on a flag. A wrong try is remembered so it can be shown at the end.
    mutating func place(_ name: String, on flag: String) -> Bool {
        guard names.contains(name), !matched.contains(flag) else { return false }
        guard name == flag else {
            mixups.append(Mixup(name: name, flag: flag))
            return false
        }
        matched.insert(flag)
        names.removeAll { $0 == name }
        return true
    }

    /// Sends the first `n` names to the back so the next ones can be seen.
    mutating func cycle(_ n: Int) {
        guard n < names.count else { return }
        names = Array(names.dropFirst(n)) + names.prefix(n)
    }
}

/// Finds the biggest flag size at which every flag fits on screen at once.
enum BoardLayout {
    static let gap: CGFloat = 8

    /// Always one frame per flag. A view is often laid out at zero size before its real one.
    static func frames(count: Int, in size: CGSize) -> [CGRect] {
        guard size.width > 0, size.height > 0 else { return Array(repeating: .zero, count: count) }
        var best = (columns: 1, width: CGFloat(0))
        for c in 1...max(1, min(count, 12)) {
            let rows = CGFloat((count + c - 1) / c)
            let w = min((size.width - gap * CGFloat(c - 1)) / CGFloat(c), (size.height - gap * (rows - 1)) / rows * 1.5)
            if w > best.width { best = (c, w) }
        }
        let c = best.columns, w = best.width, h = w / 1.5
        let rows = (count + c - 1) / c
        // Spread the slack out rather than leaving it all at one edge.
        let gx = c > 1 ? min((size.width - w * CGFloat(c)) / CGFloat(c - 1), gap * 3) : 0
        let gy = rows > 1 ? min((size.height - h * CGFloat(rows)) / CGFloat(rows - 1), gap * 3) : 0
        let x0 = (size.width - w * CGFloat(c) - gx * CGFloat(c - 1)) / 2
        let y0 = (size.height - h * CGFloat(rows) - gy * CGFloat(rows - 1)) / 2
        return (0..<count).map { i in
            CGRect(x: x0 + CGFloat(i % c) * (w + gx), y: y0 + CGFloat(i / c) * (h + gy), width: w, height: h)
        }
    }
}
