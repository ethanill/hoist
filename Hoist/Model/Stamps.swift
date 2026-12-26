import Foundation

/// A stamp to collect in the passport: what it is for, how it looks, and where it goes on its page.
/// The web version gets all of this from here, except the rules, which `web/js/stamps.js` repeats.
struct Stamp: Identifiable, Sendable {
    enum Ink: String, Sendable, CaseIterable { case blue, green, red, violet, black }

    /// The parts of a stamp's picture. `{time}` and `{date}` are filled in when it is drawn.
    enum Mark: Sendable {
        case line(String, Double)
        case solid(String)
        /// Centred on `x`, standing on `y`. `out` leaves the words blank in something solid.
        case words(String, x: Double, y: Double, size: Double, out: Bool = false)
        /// Bent round the middle of the stamp, along the top or the bottom.
        case bent(String, radius: Double, size: Double, top: Bool)
    }

    /// Where its middle goes on the page, and how many degrees it is turned.
    struct Place: Sendable {
        let x, y, turn: Double
        init(_ x: Double, _ y: Double, _ turn: Double) { (self.x, self.y, self.turn) = (x, y, turn) }
    }

    let id: String
    let title: String
    /// What to do for it.
    let task: String
    let ink: Ink
    /// 0 is the page for Flaggle, 1 the page for Learn and the generator.
    let page: Int
    let width, height: Double
    /// On a page that is wider than it is high, and on one that is higher than it is wide.
    let low, tall: Place
    let marks: [Mark]

    static let pages = ["Flaggle", "Learn and Generator"]
    /// Pages are 350 across. Stamps are drawn larger on the high ones, which have more room.
    static let pageWidth = 350.0, lowHeight = 292.0, tallHeight = 440.0, tallScale = 1.26
}

// MARK: - The rules

extension Stamp {
    /// Everything the rules look at. A round of Flaggle and a run of look-alikes leave nothing behind but their stamps, so they are passed in as they end.
    struct Done {
        var painted: Set<String> = []
        var known = 0, designs = 0
        var best: [Difficulty: Score] = [:]
        var round: (level: Difficulty, score: Score)?
        var run = 0

        var continents: Int { Set(painted.compactMap { Atlas.shared.find($0)?.continent }).count }
    }

    /// The stamps that have been earned, in the order of the passport.
    static func due(_ d: Done) -> [String] {
        let rounds = d.best.map { (level: $0.key, score: $0.value) } + (d.round.map { [$0] } ?? [])
        return all.map(\.id).filter { id in
            switch id {
            case "easy": rounds.contains { $0.level == .easy }
            case "medium": rounds.contains { $0.level == .medium }
            case "hard": rounds.contains { $0.level == .hard }
            case "clean": rounds.contains { $0.score.mistakes == 0 }
            case "minute": rounds.contains { $0.level == .easy && $0.score.total < 60 }
            case "close": rounds.contains { $0.score.mistakes == $0.level.limit - 1 }
            case "first": !d.painted.isEmpty
            case "continents": d.continents == 6
            case "fifty": d.painted.count >= 50
            case "cards": d.known >= 25
            case "pairs": d.run >= 10
            case "maker": d.designs > 0
            default: false
            }
        }
    }

    /// How far along the reader is with a stamp that takes a while.
    static func soFar(_ id: String, _ d: Done) -> String? {
        switch id {
        case "continents": "\(d.continents) of 6 so far."
        case "fifty": "\(min(d.painted.count, 50)) of 50 so far."
        case "cards": "\(min(d.known, 25)) of 25 so far."
        default: nil
        }
    }
}

// MARK: - The stamps

extension Stamp {
    static let all: [Stamp] = [
        Stamp(id: "easy", title: "Easy", task: "Finish an easy round of Flaggle.", ink: .blue, page: 0, width: 98, height: 98,
              low: Place(276.3, 115.1, -9.4), tall: Place(282.5, 160.4, -5.1), marks: [
                .line(ring(49, 49, 47.4), 2.6), .line(ring(49, 49, 31.5), 1),
                .bent("FLAGGLE", radius: 35.4, size: 12.5, top: true), .bent("EASY", radius: 44, size: 12.5, top: false),
                .solid(ring(9.5, 49, 1.7)), .solid(ring(88.5, 49, 1.7)),
                .words("{time}", x: 49, y: 55, size: 25), .words("{date}", x: 49, y: 66.5, size: 8.8)]),
        Stamp(id: "medium", title: "Medium", task: "Finish a medium round of Flaggle.", ink: .green, page: 0, width: 98, height: 98,
              low: Place(243.9, 228.8, -16), tall: Place(72.8, 367.2, -11), marks: [
                .line(sides(8, 49, 49, 51, 22.5), 2.6), .line(sides(8, 49, 49, 46.5, 22.5), 0.9),
                .words("FLAGGLE", x: 49, y: 22, size: 12), .line("M10 27L88 27M10 71L88 71", 0.9),
                .words("{time}", x: 49, y: 54, size: 31), .words("{date}", x: 49, y: 66, size: 9), .words("MEDIUM", x: 49, y: 84, size: 12)]),
        Stamp(id: "hard", title: "Hard", task: "Finish a hard round of Flaggle.", ink: .red, page: 0, width: 116, height: 84,
              low: Place(81.3, 82.7, 4.9), tall: Place(85.3, 207, -4.8), marks: [
                .line("M8 1.5L108 1.5L114.5 8L114.5 76L108 82.5L8 82.5L1.5 76L1.5 8Z", 3), .solid("M6.5 6.5L109.5 6.5L109.5 24L6.5 24Z"),
                .words("FLAGGLE", x: 58, y: 19.8, size: 13.5, out: true), .words("{time}", x: 58, y: 57, size: 38),
                .words("HARD", x: 25, y: 74, size: 14), .words("{date}", x: 79, y: 73.5, size: 10)]),
        Stamp(id: "clean", title: "No mistakes", task: "Finish any round of Flaggle without a mistake.", ink: .violet, page: 0, width: 112, height: 74,
              low: Place(144.6, 244.4, -9.6), tall: Place(201.4, 387.5, -4.7), marks: [
                .line(oval(56, 37, 54.6, 35.6), 2.6), .line(oval(56, 37, 50, 31), 0.9),
                .line("M47 18.5L53.5 25L66 11.5", 3.4), .words("NO MISTAKES", x: 56, y: 44, size: 17), .words("{date}", x: 56, y: 56, size: 9)]),
        Stamp(id: "minute", title: "Under a minute", task: "Finish an easy round in less than a minute, with the time for mistakes counted in.", ink: .black, page: 0, width: 116, height: 76,
              low: Place(175.6, 160.3, -15.9), tall: Place(147.6, 95.5, 9.6), marks: [
                .line(ring(38, 38, 36.4), 2.4), .line(ring(38, 38, 32.4), 0.9),
                .words("UNDER", x: 38, y: 25, size: 10), .words("1:00", x: 38, y: 47, size: 25), .words("{date}", x: 38, y: 58.5, size: 8.4),
                .line((0..<5).map { wave(from: 76, to: 115, y: 14 + Double($0) * 12, high: 3) }.joined(), 1.9)]),
        Stamp(id: "close", title: "Last chance", task: "Finish any round of Flaggle with only one chance left.", ink: .red, page: 0, width: 104, height: 94,
              low: Place(64.3, 182.4, -14.9), tall: Place(227.7, 276.3, 14.7), marks: [
                .line("M52 3L102 91L2 91Z", 2.8), .line("M52 13L93.5 86L10.5 86Z", 0.9),
                .words("1", x: 52, y: 58, size: 32), .words("CHANCE LEFT", x: 52, y: 71, size: 9.8), .words("{date}", x: 52, y: 81.5, size: 9)]),

        Stamp(id: "first", title: "First flag", task: "Colour a flag from memory, without peeking.", ink: .green, page: 1, width: 80, height: 98,
              low: Place(168.1, 90.9, -8.2), tall: Place(85.4, 210.8, 4.5), marks: [
                .line("M7 1.5L73 1.5L78.5 7L78.5 91L73 96.5L7 96.5L1.5 91L1.5 7Z", 2.6),
                .line("M24 45L24 11", 2.6), .solid("M25 12C34 7 41 17 57 11.5L57 32C41 37.5 34 27.5 25 32.5Z"),
                .words("FIRST FLAG", x: 40, y: 62, size: 15.5), .line("M10 67L70 67", 0.9),
                .words("FROM MEMORY", x: 40, y: 77.5, size: 9.6), .words("{date}", x: 40, y: 89, size: 9)]),
        Stamp(id: "continents", title: "Six continents", task: "Colour a flag from every continent.", ink: .blue, page: 1, width: 106, height: 106,
              low: Place(199.9, 228.7, 9.8), tall: Place(82.5, 353.5, -15.3), marks: [
                .line(ring(53, 53, 51.4), 2.6), .line(ring(53, 53, 34.5), 1.4),
                .bent("SIX CONTINENTS", radius: 38.6, size: 12.5, top: true), .bent("{date}", radius: 47, size: 10.5, top: false),
                .line(oval(53, 53, 13, 34.5) + "M53 18.5L53 87.5M18.5 53L87.5 53M24.5 34C40 42 66 42 81.5 34M24.5 72C40 64 66 64 81.5 72", 1.2)]),
        Stamp(id: "fifty", title: "Fifty flags", task: "Colour 50 flags from memory.", ink: .violet, page: 1, width: 98, height: 86,
              low: Place(292.4, 239, 10.1), tall: Place(283.3, 380.4, -5), marks: [
                .line(sides(6, 49, 43, 48, 0), 2.6), .line(sides(6, 49, 43, 43.6, 0), 0.9),
                .words("FROM MEMORY", x: 49, y: 20.5, size: 8), .words("50", x: 49, y: 54, size: 42), .words("FLAGS", x: 49, y: 66, size: 12), .words("{date}", x: 49, y: 76, size: 8.6)]),
        Stamp(id: "cards", title: "Known by sight", task: "Get 25 flashcards right three times in a row.", ink: .black, page: 1, width: 104, height: 84,
              low: Place(64.1, 83.1, -5.9), tall: Place(131.1, 96.1, 6.7), marks: [
                .line("M88 70L102.5 70L102.5 1.5L18 1.5L18 13", 1.6), .line("M1.5 14.5L87 14.5L87 82.5L1.5 82.5Z", 2.6),
                .words("25", x: 44, y: 51, size: 36), .words("KNOWN BY SIGHT", x: 44, y: 63, size: 11), .words("{date}", x: 44, y: 75, size: 9)]),
        Stamp(id: "pairs", title: "Ten in a row", task: "Tell ten pairs of look-alikes apart without a miss.", ink: .red, page: 1, width: 112, height: 88,
              low: Place(97.1, 186.2, 14.7), tall: Place(263.3, 163.7, 9.6), marks: [
                .line(ring(38, 31, 29.6), 2.4), .line(ring(74, 31, 29.6), 2.4),
                .words("LOOK", x: 25, y: 34.5, size: 10.5), .words("10", x: 56, y: 38, size: 20), .words("ALIKE", x: 87.5, y: 34.5, size: 10.5),
                .words("TEN IN A ROW", x: 56, y: 75, size: 15), .words("{date}", x: 56, y: 86, size: 9)]),
        Stamp(id: "maker", title: "Flag maker", task: "Save a flag you made in the generator.", ink: .green, page: 1, width: 112, height: 80,
              low: Place(277.9, 131.1, -14.2), tall: Place(213.9, 286.2, -9.5), marks: [
                .line("M3 1L3 79", 3.6), .line("M8 6L110 6L95 36L110 66L8 66Z", 2.6),
                .words("GENERATOR", x: 50, y: 20, size: 10), .words("FLAG MAKER", x: 51.5, y: 41, size: 16.2), .words("{date}", x: 50, y: 56, size: 9.4)]),
    ]

    static func find(_ id: String) -> Stamp? { all.first { $0.id == id } }

    /// The emblem on the front of the passport, 120 by 120: a flag on its hoist, over the lines of a globe.
    static let crest: [Mark] = [
        .line(ring(60, 60, 57), 2.4), .line(ring(60, 60, 51.5), 0.9),
        .line("M12 78C34 68 86 68 108 78M23 95C42 86 78 86 97 95M60 71L60 111M46 71.500C38 84 36 97 39 107M74 71.500C82 84 84 97 81 107", 1.1),
        .line("M42 74L42 19", 3), .solid(ring(42, 16, 2.6)),
        .line("M44 23C55 17 65 29 90 22L82 36L90 50C65 57 55 45 44 51", 2.4), .solid("M44 25.500L61 37L44 48.500Z"),
    ]

    // Shapes, in the few path commands that both versions read.

    private static func n(_ v: Double) -> String { String((v * 100).rounded() / 100) }

    private static func oval(_ x: Double, _ y: Double, _ a: Double, _ b: Double) -> String {
        let k = 0.5523, p = a * k, q = b * k
        return "M\(n(x - a)) \(n(y))C\(n(x - a)) \(n(y - q)) \(n(x - p)) \(n(y - b)) \(n(x)) \(n(y - b))C\(n(x + p)) \(n(y - b)) \(n(x + a)) \(n(y - q)) \(n(x + a)) \(n(y))"
            + "C\(n(x + a)) \(n(y + q)) \(n(x + p)) \(n(y + b)) \(n(x)) \(n(y + b))C\(n(x - p)) \(n(y + b)) \(n(x - a)) \(n(y + q)) \(n(x - a)) \(n(y))Z"
    }
    private static func ring(_ x: Double, _ y: Double, _ r: Double) -> String { oval(x, y, r, r) }

    private static func sides(_ count: Int, _ x: Double, _ y: Double, _ r: Double, _ turn: Double) -> String {
        (0..<count).map { i in
            let a = (turn + 360 / Double(count) * Double(i)) * .pi / 180
            return (i == 0 ? "M" : "L") + "\(n(x + r * cos(a))) \(n(y + r * sin(a)))"
        }.joined() + "Z"
    }

    private static func wave(from a: Double, to b: Double, y: Double, high: Double) -> String {
        let w = (b - a) / 2
        return "M\(n(a)) \(n(y))" + (0..<2).map { i in
            let x = a + Double(i) * w
            return "C\(n(x + w * 0.3)) \(n(y - high * 2)) \(n(x + w * 0.7)) \(n(y + high * 2)) \(n(x + w)) \(n(y))"
        }.joined()
    }
}
