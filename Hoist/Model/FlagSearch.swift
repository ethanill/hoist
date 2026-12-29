import Foundation

/// Finds flags by country, by capital, or by what is on them: "bird", "green star", "red white blue".
/// Forgives plurals and typing mistakes. What is on each flag is listed in `Tools/search`.
final class FlagSearch: Sendable {
    static let shared = FlagSearch(Atlas.shared.countries)

    struct Hit: Identifiable, Sendable {
        let country: Country
        /// What on the flag answers the search, such as "Yellow eagle". Empty when it is only a colour.
        let why: [String]
        var id: String { country.code }
    }

    struct Results: Sendable {
        /// Countries called this, or whose capital is.
        var named: [Country] = []
        /// Flags that show this.
        var showing: [Hit] = []
        /// What was looked for on the flags, if the spelling had to be guessed.
        var insteadOf: String?
        var isEmpty: Bool { named.isEmpty && showing.isEmpty }
    }

    private struct Item: Sendable {
        let caption: String?
        let words: Set<String>
    }
    private struct Entry: Sendable {
        let country: Country
        let names: [String]
        let items: [Item]
    }
    /// One word of the search, and the words on flags it could stand for.
    private struct Term {
        let typed: String
        let words: Set<String>
        let describes: Bool
    }

    private let entries: [Entry]
    /// Every word that finds something, with how many flags it finds.
    private let known: [String: Int]
    /// Words that say what something is like, not what it is.
    private let describing: Set<String>
    private let colours: Set<String>

    /// These belong to the word after them: "light blue" is one colour.
    private static let shades: Set<String> = ["light", "dark", "pale", "sky"]
    private static let filler: Set<String> = ["a", "an", "the", "and", "of", "any", "all", "some", "is", "are", "it", "its", "st"]
    /// Words that end a description: in "red flag with a star" the star need not be red.
    private static let breaks: Set<String> = ["flag", "with", "has", "have", "that", "on", "in", "plus", "or"]

    init(_ countries: [Country]) {
        var cut: [String: [String]] = [:]
        func words(_ phrases: [String]) -> Set<String> {
            Set(
                phrases.flatMap { p in
                    if let done = cut[p] { return done }
                    let w = Self.split(p).filter { !Self.filler.contains($0) }
                    cut[p] = w
                    return w
                })
        }
        var describing: Set<String> = [], colours: Set<String> = [], known: [String: Int] = [:]
        entries = countries.map { c in
            let items = c.elements.map { e in
                let d = words(e.describes)
                describing.formUnion(d)
                if e.names.isEmpty { colours.formUnion(d) }
                return Item(caption: e.names.isEmpty ? nil : e.name, words: d.union(words(e.names)))
            }
            for w in items.reduce(into: Set<String>(), { $0.formUnion($1.words) }) { known[w, default: 0] += 1 }
            return Entry(country: c, names: Self.split("\(c.name) \(c.spokenName) \(c.capital)", plain: true), items: items)
        }
        self.known = known
        self.describing = describing
        self.colours = colours
    }

    func find(_ text: String) -> Results {
        let typed = Self.split(text, plain: true)
        guard !typed.isEmpty else { return Results() }
        var found = Results()
        found.named = entries.filter { e in typed.allSatisfy { t in e.names.contains { $0.hasPrefix(t) } } }.map(\.country)
        found.showing = showing(text, guess: false).hits
        guard found.isEmpty else { return found }

        // Nothing starts like this. Look inside names, then for the nearest spelling of a name or a thing.
        let whole = text.trimmingCharacters(in: .whitespaces)
        found.named = entries.map(\.country).filter {
            $0.name.localizedStandardContains(whole) || $0.spokenName.localizedStandardContains(whole)
                || $0.capital.localizedStandardContains(whole)
        }
        guard found.isEmpty else { return found }
        let near = nearNames(typed), thing = showing(text, guess: true)
        if near.slips <= thing.slips { found.named = near.countries }
        if thing.slips <= near.slips, !thing.hits.isEmpty {
            found.showing = thing.hits
            found.insteadOf = thing.read
        }
        return found
    }

    // MARK: What is on a flag

    private func showing(_ text: String, guess: Bool) -> (hits: [Hit], read: String, slips: Int) {
        var asks: [[Term]] = [], waiting: [Term] = [], read: [String] = [], slips = 0
        /// Colours with nothing to describe are the flag's own, one by one.
        func flush() {
            var shade: [Term] = []
            for t in waiting {
                shade.append(t)
                if !Self.shades.contains(t.typed) { asks.append(shade); shade = [] }
            }
            if !shade.isEmpty { asks.append(shade) }
            waiting = []
        }
        let pieces = text.split(whereSeparator: { ",;+&/".contains($0) }).map {
            Self.split(String($0)).filter { !Self.filler.contains($0) }
        }
        for (p, piece) in pieces.enumerated() {
            for (i, w) in piece.enumerated() {
                if Self.breaks.contains(w) { flush(); continue }
                // The start of a word still being typed: "green s".
                if w.count < 3, known[w] == nil, p == pieces.count - 1, i == piece.count - 1, !read.isEmpty { continue }
                guard let (term, slip) = look(up: w, guess: guess) else { return ([], "", .max) }
                slips += slip
                read.append(term.typed)
                waiting.append(term)
                if !term.describes { asks.append(waiting); waiting = [] }
            }
            flush()
        }
        guard !asks.isEmpty else { return ([], "", .max) }
        var hits = answers(asks, details: false)
        if hits.isEmpty { hits = answers(asks, details: true) }
        if hits.isEmpty {
            // No flag has, say, a purple star. Offer the flags with a star and purple anywhere.
            waiting = asks.flatMap { $0 }
            asks = []
            flush()
            hits = answers(asks, details: true)
        }
        return (hits, read.joined(separator: " "), hits.isEmpty ? .max : slips)
    }

    /// Flags where every ask is met, each by a single thing on the flag. A colour alone means a main
    /// colour of the flag, unless details are wanted: only small things are purple.
    private func answers(_ asks: [[Term]], details: Bool) -> [Hit] {
        entries.compactMap { e in
            var why: [String] = []
            for ask in asks {
                let met = e.items.filter { i in ask.allSatisfy { !$0.words.isDisjoint(with: i.words) } }
                if met.contains(where: { $0.caption == nil }) { continue }
                if met.isEmpty || (!details && ask.allSatisfy(\.describes) && ask.contains { !$0.words.isDisjoint(with: colours) }) {
                    return nil
                }
                for c in met.compactMap(\.caption).prefix(2) where !why.contains(c) { why.append(c) }
            }
            return Hit(country: e.country, why: why)
        }
    }

    private func look(up w: String, guess: Bool) -> (Term, slips: Int)? {
        func term(_ words: Set<String>, as typed: String) -> Term {
            Term(typed: typed, words: words, describes: words.isSubset(of: describing))
        }
        if known[w] != nil { return (term([w], as: w), 0) }
        if w.count >= 3 {
            let begun = Set(known.keys.filter { $0.hasPrefix(w) })
            if !begun.isEmpty { return (term(begun, as: w), 0) }
        }
        guard guess else { return nil }
        // The commonest of the nearest words, preferring those that begin alike.
        let near = known.compactMap { k, n in Self.slips(w, k).map { (word: k, slips: $0, alike: k.first == w.first, flags: n) } }
        guard
            let best = near.min(by: { a, b in
                if a.slips != b.slips { return a.slips < b.slips }
                if a.alike != b.alike { return a.alike }
                if a.flags != b.flags { return a.flags > b.flags }
                return a.word < b.word
            })
        else { return nil }
        return (term([best.word], as: best.word), best.slips)
    }

    // MARK: Names

    private func nearNames(_ typed: [String]) -> (countries: [Country], slips: Int) {
        var best = Int.max, found: [Country] = []
        for e in entries {
            var total = 0
            for t in typed {
                guard let s = e.names.compactMap({ $0.hasPrefix(t) ? 0 : Self.slips(t, $0) }).min() else { total = .max; break }
                total += s
            }
            if total < best { best = total; found = [] }
            if total == best, best < .max { found.append(e.country) }
        }
        return (found, best)
    }

    // MARK: Words

    /// Lower case, no accents, singular. "Six-pointed" stays one word, so that its six is not a count.
    static func split(_ text: String, plain: Bool = false) -> [String] {
        let low = text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s\\b", with: "", options: .regularExpression)
        if plain { return low.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        return low.replacingOccurrences(of: "[- ]point(ed|s)?\\b", with: "pointed", options: .regularExpression)
            .split { !$0.isLetter && !$0.isNumber }.map { singular(String($0)) }
    }

    private static func singular(_ w: String) -> String {
        guard w.count > 3 else { return w }
        if w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.hasSuffix("eaves") { return String(w.dropLast(3)) + "f" }
        for end in ["sses", "ches", "shes", "xes", "oes"] where w.hasSuffix(end) { return String(w.dropLast(2)) }
        for end in ["ss", "us", "is"] where w.hasSuffix(end) { return w }
        return w.hasSuffix("s") ? String(w.dropLast()) : w
    }

    /// How many letters are missing, extra, wrong or swapped, or nil if that is too many to be a slip.
    static func slips(_ a: String, _ b: String) -> Int? {
        let a = Array(a), b = Array(b), most = a.count < 4 ? 0 : a.count < 6 ? 1 : 2
        guard most > 0, abs(a.count - b.count) <= most else { return nil }
        var before: [Int] = [], last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where j <= b.count {
                row[j] = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { row[j] = min(row[j], before[j - 2] + 1) }
            }
            (before, last) = (last, row)
        }
        let n = last[b.count]
        // Two slips only if it at least begins the same way.
        return n <= most && (n < 2 || a.first == b.first) ? n : nil
    }
}
