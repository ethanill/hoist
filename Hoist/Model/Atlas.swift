import Foundation

struct Country: Codable, Identifiable, Hashable, Sendable {
    struct Part: Codable, Hashable, Sendable {
        let title: String
        let text: String
        /// Shapes this meaning refers to, and which of their colours. No colours means the whole shape.
        let paths: [Int]
        let colors: [RGB]?
    }

    /// Something on the flag, or one of its colours, with the words that find it. See `FlagSearch`.
    struct Element: Codable, Hashable, Sendable {
        let name: String
        let describes: [String]
        /// What it is, and what it is a kind of. Empty for a colour of the flag as a whole.
        let names: [String]
    }

    let code: String
    let name: String
    let capital: String
    let continent: String
    let adopted: String
    /// People living there, by the UN's estimate for July 2023. See `Tools/populations.txt`.
    let population: Int
    let ratio: String
    let aspect: Double
    let history: String
    let parts: [Part]
    let elements: [Element]

    var id: String { code }

    /// "Congo, DR" reads as "DR Congo" everywhere except the index.
    var spokenName: String {
        let bits = name.components(separatedBy: ", ")
        guard bits.count == 2 else { return name }
        return bits[1] == "Republic" ? "Republic of the \(bits[0])" : "\(bits[1]) \(bits[0])"
    }

    var letter: String {
        String(name.folding(options: .diacriticInsensitive, locale: nil).prefix(1)).uppercased()
    }

    static func == (a: Country, b: Country) -> Bool { a.code == b.code }
    func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// What a flag can lend to the generator, without loading its artwork.
struct KitEntry: Decodable, Sendable {
    let layout: Int
    let palette: [RGB]
    let field: [RGB]
    let motif: Int
}

/// All bundled flag data. Reads once, caches artwork as it is asked for.
final class Atlas: @unchecked Sendable {
    static let shared = Atlas()

    let countries: [Country]
    let kit: [String: KitEntry]
    private let byCode: [String: Country]
    private var drawings: [String: FlagDrawing] = [:]
    private let lock = NSLock()

    private init() {
        let list = Atlas.load("flags", [Country].self)
        countries = list.sorted { $0.name.compare($1.name, options: [.diacriticInsensitive, .caseInsensitive]) == .orderedAscending }
        kit = Atlas.load("kit", [String: KitEntry].self)
        byCode = Dictionary(uniqueKeysWithValues: list.map { ($0.code, $0) })
    }

    subscript(code: String) -> Country { byCode[code]! }

    func find(_ code: String) -> Country? { byCode[code] }

    func drawing(_ code: String) -> FlagDrawing {
        lock.withLock {
            if let d = drawings[code] { return d }
            let url = Atlas.url("art/\(code)", "json")!
            let d = FlagDrawing(try! JSONDecoder().decode(FlagArt.self, from: Data(contentsOf: url)))
            if drawings.count > 40 { drawings.removeAll() }
            drawings[code] = d
            return d
        }
    }

    static func load<T: Decodable>(_ name: String, _ type: T.Type) -> T {
        guard let url = url(name, "json"), let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(T.self, from: data)
        else { fatalError("FlagData/\(name).json is missing or damaged. Run Tools/build_art.sh.") }
        return value
    }

    static func url(_ path: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: path, withExtension: ext, subdirectory: "FlagData")
    }

    /// The flag for today: the same all day, different tomorrow, every flag once per cycle.
    func today(_ date: Date = .now) -> Country {
        let day = Calendar.current.dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: date).day ?? 0
        return countries[(day * 83 % countries.count + countries.count) % countries.count]
    }
}
