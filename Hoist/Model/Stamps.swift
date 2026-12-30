import Foundation

/// A stamp to collect in the passport: what it is for, how it looks, and where it goes on its page.
/// The web version gets all of this from here, except the rules, which `web/js/stamps.js` repeats.
struct Stamp: Identifiable, Sendable {
    /// Gold is foil and not ink, and is for the top prize alone.
    enum Ink: String, Sendable, CaseIterable { case blue, green, red, violet, black, gold }

    /// The parts of a stamp's picture. `{time}` and `{date}` are filled in when it is drawn.
    /// `out` clears a space in what is already there.
    enum Mark: Sendable {
        case line(String, Double, out: Bool = false)
        case solid(String, out: Bool = false)
        /// Centred on `x`, standing on `y`. `out` leaves the words blank in something solid.
        case words(String, x: Double, y: Double, size: Double, out: Bool = false)
        /// Bent round a point halfway across the stamp and as far down, along the top or the bottom of a ring.
        case bent(String, radius: Double, size: Double, top: Bool, out: Bool = false)
    }

    /// Where its middle goes on the page, and how many degrees it is turned.
    struct Place: Sendable {
        let x, y, turn: Double
        init(_ x: Double, _ y: Double, _ turn: Double) { (self.x, self.y, self.turn) = (x, y, turn) }
    }

    /// The stamps for finishing The Gauntlet and False Flag.
    static let prize = "prize", spotter = "spotter"

    let id: String
    let title: String
    /// What to do for it.
    let task: String
    let ink: Ink
    /// Which of `pages` it is on.
    let page: Int
    let width, height: Double
    /// On a page that is wider than it is high, and on one that is higher than it is wide.
    let low, tall: Place
    let marks: [Mark]

    /// How large it is on its page. The top prize has one to itself.
    var fit: Double { ink == .gold ? 1.3 : 1 }
    /// Lines thinner than this are engraving, which the outline of a stamp does without.
    static let fine = 0.8

    /// They come in pairs, side by side, so it opens at Flaggle and False Flag. Orienteering has a stamp for every map, and so the most pages.
    static let pages = [
        "Flaggle", "False Flag", "Orienteering: Europe", "Orienteering: Asia", "Orienteering: Africa", "Orienteering: Americas and oceans",
        "The other games", "The Gauntlet"
    ]
    /// Pages are 350 across. Stamps are drawn larger on the high ones, which have more room.
    static let pageWidth = 350.0, lowHeight = 292.0, tallHeight = 440.0, tallScale = 1.26
}

// MARK: - The rules

extension Stamp {
    /// Everything the rules look at. Only the best rounds are kept, so the one that is being played is passed in as well.
    struct Done {
        var painted: Set<String> = []
        var known = 0, designs = 0
        /// Flaggle: the best scores, and a round that has just been finished.
        var best: [Difficulty: Score] = [:]
        var round: (level: Difficulty, score: Score)?
        /// The maps of Orienteering that have been finished, and those without a mistake.
        var routes: Set<String> = [], cleanRoutes: Set<String> = []
        /// False Flag: the best score, whether it has been finished without a mistake, a game that has just been finished, and how one stands
        /// after an answer.
        var pairs: Score?, cleanPairs = false, finished: Score?, spotting: Spotting?
        /// Whether The Gauntlet has been finished.
        var gauntlet = false

        /// How many pairs were told apart since the last mistake, which one was last, and all the mistakes so far.
        struct Spotting { var run = 0, pair: Set<String> = [], mistakes = 0 }

        var continents: Int { Set(painted.compactMap { Atlas.shared.find($0)?.continent }).count }
    }

    /// The stamps that have been earned, in the order of the passport.
    static func due(_ d: Done) -> [String] {
        let rounds = d.best.map { (level: $0.key, score: $0.value) } + (d.round.map { [$0] } ?? []),
            games = [d.pairs, d.finished].compactMap(\.self)
        return all.map(\.id).filter { id in
            switch id {
            case prize: d.gauntlet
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
            case spotter: d.pairs != nil
            case "pairs": (d.spotting?.run ?? 0) >= 10
            case "chad": d.spotting.map { $0.run > 0 && $0.pair == ["td", "ro"] } ?? false
            case "fool": d.cleanPairs
            case "eagle": games.contains { $0.total < 180 }
            case "dove": games.contains { $0.mistakes == PairRound.limit - 1 }
            case "plank": d.spotting?.mistakes == PairRound.limit
            case "maker": d.designs > 0
            case "straight": !d.cleanRoutes.isEmpty
            case "world": Region.all.allSatisfy { d.routes.contains($0.id) }
            default: d.routes.contains(id)  // the stamp of a map has its name
            }
        }
    }

    /// How far along the reader is with a stamp that takes a while.
    static func soFar(_ id: String, _ d: Done) -> String? {
        switch id {
        case "continents": "\(d.continents) of 6 so far."
        case "fifty": "\(min(d.painted.count, 50)) of 50 so far."
        case "cards": "\(min(d.known, 25)) of 25 so far."
        case prize, spotter, "easy", "medium", "hard": "Your best time gets stamped here."
        case "world": "\(d.routes.count) of \(Region.all.count) so far."
        default: Region.all.contains { $0.id == id } ? "Your best time gets stamped here." : nil
        }
    }
}

// MARK: - The stamps

extension Stamp {
    /// Page by page, but the top prize comes first wherever stamps are listed.
    static let all: [Stamp] = [
        Stamp(
            id: prize, title: "Flag Shagger", task: "The top prize, for the truly depraved. Finish The Gauntlet, however long it takes.",
            ink: .gold, page: 7, width: 136, height: 177,
            low: Place(175, 160.5, 2.8), tall: Place(175, 236, 2.1), marks: beast),
        Stamp(
            id: "easy", title: "Easy", task: "Match all 10 flags on Easy.", ink: .blue, page: 0, width: 98, height: 98,
            low: Place(62.3, 88.1, 8.9), tall: Place(80.6, 237, -2.5),
            marks: [
                .line(ring(49, 49, 47.4), 2.6), .line(ring(49, 49, 31.5), 1),
                .bent("FLAGGLE", radius: 35.4, size: 12.5, top: true), .bent("EASY", radius: 44, size: 12.5, top: false),
                .solid(ring(9.5, 49, 1.7)), .solid(ring(88.5, 49, 1.7)),
                .words("{time}", x: 49, y: 55, size: 25), .words("{date}", x: 49, y: 66.5, size: 8.8)
            ]),
        Stamp(
            id: "medium", title: "Medium", task: "Match all 25 flags on Medium.", ink: .green, page: 0, width: 98, height: 98,
            low: Place(286.3, 181.7, -2.4), tall: Place(254.5, 351.4, -5.6),
            marks: [
                .line(sides(8, 49, 49, 51, 22.5), 2.6), .line(sides(8, 49, 49, 46.5, 22.5), 0.9),
                .words("FLAGGLE", x: 49, y: 22, size: 12), .line("M10 27L88 27M10 71L88 71", 0.9),
                .words("{time}", x: 49, y: 54, size: 31), .words("{date}", x: 49, y: 66, size: 9), .words("MEDIUM", x: 49, y: 84, size: 12)
            ]),
        Stamp(
            id: "hard", title: "Hard", task: "Match all 25 flags on Hard.", ink: .red, page: 0, width: 116, height: 84,
            low: Place(77, 229.3, 5.6), tall: Place(97.7, 370.3, 2.3),
            marks: [
                .line("M8 1.5L108 1.5L114.5 8L114.5 76L108 82.5L8 82.5L1.5 76L1.5 8Z", 3), .solid("M6.5 6.5L109.5 6.5L109.5 24L6.5 24Z"),
                .words("FLAGGLE", x: 58, y: 19.8, size: 13.5, out: true), .words("{time}", x: 58, y: 57, size: 38),
                .words("HARD", x: 25, y: 74, size: 14), .words("{date}", x: 79, y: 73.5, size: 10)
            ]),
        Stamp(
            id: "clean", title: "No mistakes", task: "Finish any round of Flaggle without a single mistake.", ink: .violet, page: 0,
            width: 112, height: 74,
            low: Place(163.9, 138.1, -9.1), tall: Place(251.4, 89.5, 5.4),
            marks: [
                .line(oval(56, 37, 54.6, 35.6), 2.6), .line(oval(56, 37, 50, 31), 0.9),
                .line("M47 18.5L53.5 25L66 11.5", 3.4), .words("NO MISTAKES", x: 56, y: 44, size: 17),
                .words("{date}", x: 56, y: 56, size: 9)
            ]),
        Stamp(
            id: "minute", title: "Under a minute", task: "Finish Easy in under a minute, penalties included.", ink: .black, page: 0,
            width: 116, height: 76,
            low: Place(273.6, 78.7, 2.2), tall: Place(242.1, 210.2, 8.6),
            marks: [
                .line(ring(38, 38, 36.4), 2.4), .line(ring(38, 38, 32.4), 0.9),
                .words("UNDER", x: 38, y: 25, size: 10), .words("1:00", x: 38, y: 47, size: 25),
                .words("{date}", x: 38, y: 58.5, size: 8.4),
                .line((0..<5).map { wave(from: 76, to: 115, y: 14 + Double($0) * 12, high: 3) }.joined(), 1.9)
            ]),
        Stamp(
            id: "close", title: "Last chance", task: "Finish a round of Flaggle with just one chance to spare.", ink: .red, page: 0,
            width: 104, height: 94,
            low: Place(206.5, 227.6, -6), tall: Place(77.4, 100.3, -8.8),
            marks: [
                .line("M52 3L102 91L2 91Z", 2.8), .line("M52 13L93.5 86L10.5 86Z", 0.9),
                .words("1", x: 52, y: 58, size: 32), .words("CHANCE LEFT", x: 52, y: 71, size: 9.8),
                .words("{date}", x: 52, y: 81.5, size: 9)
            ]),

        Stamp(
            id: spotter, title: "Twin spotter", task: "Get through all \(LookAlike.all.count) pairs in False Flag.", ink: .violet, page: 1,
            width: 86, height: 122,
            low: Place(48.6, 202.4, 9.2), tall: Place(85.2, 228.4, 8.9),
            marks: [
                // A magnifying glass.
                .line(ring(43, 43, 41.5), 3), .line(ring(43, 43, 28.6), 0.9),
                .bent("FALSE FLAG", radius: 31.6, size: 10.8, top: true), .bent("TWIN SPOTTER", radius: 39, size: 10, top: false),
                .words("{time}", x: 43, y: 49, size: 22), .words("{date}", x: 43, y: 59, size: 7.8),
                .line("M43 85L43 92", 5),
                .solid("M36 95C36 92 38 91 40 91L46 91C48 91 50 92 50 95L51 116C51 119 48 121 43 121C38 121 35 119 35 116Z")
            ]),
        Stamp(
            id: "pairs", title: "Ten in a row", task: "Get ten pairs right in a row in False Flag.", ink: .red, page: 1, width: 112,
            height: 88,
            low: Place(179.9, 85, -10.5), tall: Place(229.4, 91.8, -5.9),
            marks: [
                .line(ring(38, 31, 29.6), 2.4), .line(ring(74, 31, 29.6), 2.4),
                .words("FALSE", x: 25, y: 34.5, size: 10.5), .words("10", x: 56, y: 38, size: 20),
                .words("FLAG", x: 87.5, y: 34.5, size: 10.5),
                .words("TEN IN A ROW", x: 56, y: 75, size: 15), .words("{date}", x: 56, y: 86, size: 9)
            ]),
        Stamp(
            id: "chad", title: "Chad or Romania?", task: "Tell Chad from Romania in False Flag.", ink: .blue, page: 1, width: 112,
            height: 80,
            low: Place(66.9, 92.6, -2.1), tall: Place(85.5, 379.9, 2),
            marks: [
                .line("M5 1.5L107 1.5L110.5 5L110.5 75L107 78.5L5 78.5L1.5 75L1.5 5Z", 2.6),
                .words("SPOT THE DIFFERENCE", x: 56, y: 14, size: 9.6), .words("CHAD OR ROMANIA?", x: 56, y: 62, size: 13),
                .words("{date}", x: 56, y: 73, size: 9),
                // Colours as engravers show them: lines across for blue, dots for yellow and upright lines for red. Chad's blue is a little darker,
                // so it has a line more.
                .line(bands(x: 9), 0.9), .line(bands(x: 58.5), 0.9),
                .line(engraving(x: 9, blue: 7), 0.7), .line(engraving(x: 58.5, blue: 6), 0.7)
            ]),
        Stamp(
            id: "fool", title: "Nobody's fool",
            task: "Get through all \(LookAlike.all.count) pairs in False Flag without a single mistake.", ink: .red,
            page: 1, width: 108, height: 92,
            low: Place(284.1, 234.2, -7.2), tall: Place(266.2, 368.7, 5.3),
            marks: [
                // The cap of a jester, with its bells.
                .line("M13 60C14 50 15 44 8 38C14 20 34 18 40 41C38 47 37 54 37 60Z", 2.4),
                .line("M95 60C94 50 93 44 100 38C94 20 74 18 68 41C70 47 71 54 71 60Z", 2.4),
                .solid("M37 60C37 40 45 26 54 13C63 26 71 40 71 60Z"),
                .line(ring(7, 43.5, 4.6), 2.2), .line(ring(101, 43.5, 4.6), 2.2), .line(ring(54, 7, 4.6), 2.2),
                .solid("M5 62L103 62L103 79L5 79Z"), .words("NOBODY'S FOOL", x: 54, y: 75.2, size: 13.8, out: true),
                .words("{date}", x: 54, y: 90, size: 9.4)
            ]),
        Stamp(
            id: "eagle", title: "Eagle-eyed", task: "Finish False Flag in under three minutes, penalties included.", ink: .blue, page: 1,
            width: 118, height: 90,
            low: Place(200.6, 174.4, 2), tall: Place(275.8, 200.1, -9.1),
            marks: [
                // An eye under a stern brow.
                .solid("M3 25C24 6 62 -4 115 13C116 16 114 18 111 18C66 6 34 13 7 32C3 32 1 29 3 25Z"),
                .line("M8 41C24 25 42 19 59 19C78 19 98 27 112 40C98 56 78 64 59 64C41 64 24 57 8 41Z", 2.6),
                .solid(ring(59, 41.5, 22.2)), .line(ring(59, 41.5, 25.8), 0.9),
                .words("UNDER", x: 59, y: 32, size: 8, out: true), .words("3:00", x: 59, y: 49.5, size: 19, out: true),
                .words("EAGLE-EYED", x: 59, y: 79, size: 14.5), .words("{date}", x: 59, y: 89, size: 9)
            ]),
        Stamp(
            id: "dove", title: "Last dove standing", task: "Finish False Flag with just one chance to spare.", ink: .green, page: 1,
            width: 106, height: 88,
            low: Place(285.7, 88.1, 5.1), tall: Place(79.1, 92, -2.4),
            marks: [
                .line("M1.5 1.5L104.5 1.5L104.5 86.5L1.5 86.5Z", 2.6), .line("M5.5 5.5L100.5 5.5L100.5 82.5L5.5 82.5Z", 0.9),
                .solid(scaled(ChanceFlag.left.shapes[1].d, 1.75, x: 13.5, y: 6)),
                .solid(scaled(ChanceFlag.left.shapes[2].d, 1.75, x: 13.5, y: 6)),
                .words("LAST DOVE STANDING", x: 53, y: 66.5, size: 10.6), .words("{date}", x: 53, y: 77.5, size: 9)
            ]),
        Stamp(
            id: "plank", title: "Walk the plank", task: "Lose all \(PairRound.limit) chances in one game of False Flag.", ink: .black,
            page: 1,
            width: 114, height: 94,
            low: Place(130.2, 235, -3.3), tall: Place(178, 263.1, -5.4),
            marks: [
                .solid(scaled(ChanceFlag.lost.shapes[1].d, 1.7, x: 16.2, y: -2)),
                .solid("M2 56L112 56L112 73L2 73Z"), .words("WALK THE PLANK", x: 57, y: 69.2, size: 14, out: true),
                .words("{date}", x: 57, y: 83, size: 9),
                .line(wave(from: 6, to: 57, y: 89.5, high: 2.4) + wave(from: 57, to: 108, y: 89.5, high: 2.4), 1.7)
            ]),

        // Orienteering. A passport is stamped for the places it has been, so there is one for every map.
        map("western-europe", "WESTERN EUROPE", .ring, .blue, 2, Place(65.7, 132.1, -8.5), Place(114.1, 357.3, -7.7)),
        map("central-europe", "CENTRAL EUROPE", .plate, .red, 2, Place(72.9, 229.5, 4.4), Place(114.6, 234.5, -9.4)),
        map("baltic", "THE BALTIC", .hexagon, .green, 2, Place(286.3, 231, -5), Place(264.1, 212.6, -4.6)),
        map("balkans", "BALKANS", .diamond, .violet, 2, Place(196.8, 193.2, -15.7), Place(252.4, 357.8, 15.8)),
        map("mediterranean", "MEDITERRANEAN", .oval, .black, 2, Place(168.1, 79.3, -8.8), Place(228.4, 91.1, -5)),
        map("black-sea", "THE BLACK SEA", .arch, .blue, 2, Place(288.2, 106.3, 5.8), Place(78.1, 103, -4.5)),

        map("levant", "THE LEVANT", .arch, .red, 3, Place(61, 133.6, -7.5), Place(88.7, 349.1, -11.7)),
        map("arabia", "ARABIA", .octagon, .black, 3, Place(287.8, 90.7, -5.3), Place(250.4, 243, -9.1)),
        map("central-asia", "CENTRAL ASIA", .ticket, .violet, 3, Place(72.6, 230.9, -6.9), Place(114.5, 91.8, -6.5)),
        map("south-asia", "SOUTH ASIA", .shield, .green, 3, Place(190.2, 188.7, 4.6), Place(263.9, 110, 12.4)),
        map("southeast-asia", "SOUTHEAST ASIA", .ring, .red, 3, Place(287.9, 227.4, -9.9), Place(93.5, 215.6, 14.7)),
        map("east-asia", "EAST ASIA", .plate, .blue, 3, Place(169.5, 85.7, -11.2), Place(258.7, 371.6, 4)),

        map("north-africa", "NORTH AFRICA", .ticket, .green, 4, Place(273.4, 77.6, 4), Place(103.4, 370.8, 8.8)),
        map("west-africa", "WEST AFRICA", .octagon, .red, 4, Place(166.8, 135.5, 9), Place(123.2, 247.9, -5.8)),
        map("central-africa", "CENTRAL AFRICA", .ring, .violet, 4, Place(288.9, 174, -6.3), Place(260.2, 225.1, -13.3)),
        map("east-africa", "EAST AFRICA", .shield, .black, 4, Place(67.9, 91, 5.4), Place(256, 363.5, 7.4)),
        map("southern-africa", "SOUTHERN AFRICA", .plate, .blue, 4, Place(178.6, 233.3, -7.2), Place(257.2, 97.9, 8.3)),
        Stamp(
            id: "straight", title: "No wrong turns", task: "Finish any map in Orienteering without a single mistake.", ink: .red, page: 4,
            width: 96, height: 96,
            low: Place(60.3, 231.5, 4.8), tall: Place(81.2, 102.9, -5.4),
            marks: [
                // The marker that runners look for: a square cut from corner to corner, white above and solid below.
                .line("M3 3L93 3L93 93L3 93Z", 2.8), .solid("M87.5 8.5L87.5 87.5L8.5 87.5Z"),
                .words("NO", x: 21, y: 25, size: 15.5), .words("WRONG", x: 31, y: 41, size: 15.5),
                .words("TURNS", x: 64, y: 67, size: 15.5, out: true), .words("{date}", x: 60, y: 80.5, size: 9.4, out: true)
            ]),

        map("north-america", "NORTH AMERICA", .plate, .violet, 5, Place(171.3, 77.1, -4), Place(260.6, 90.5, -4.9)),
        map("central-america", "CENTRAL AMERICA", .ring, .green, 5, Place(291.9, 84.1, 12.3), Place(266, 207.9, -10.8)),
        map("eastern-caribbean", "CARIBBEAN", .hexagon, .blue, 5, Place(157.2, 235.1, -4), Place(78.9, 208.1, 14.5)),
        map("south-america", "SOUTH AMERICA", .arch, .red, 5, Place(58.8, 92.3, -4), Place(273.3, 360.9, -4)),
        map("indian-ocean", "INDIAN OCEAN", .oval, .black, 5, Place(282.9, 241.6, -8.4), Place(94.4, 89.8, 7.2)),
        map("pacific", "PACIFIC", .diamond, .blue, 5, Place(227.8, 167.5, 14.7), Place(172.1, 285.4, 5)),
        Stamp(
            id: "world", title: "Round the world", task: "Finish all 23 maps in Orienteering.", ink: .violet, page: 5, width: 112,
            height: 112,
            low: Place(64.2, 206, -15.7), tall: Place(79.7, 360.3, 15.9),
            marks: [
                // A compass, with its points past the ring.
                .line(ring(56, 56, 43), 2.6), .line(ring(56, 56, 28.5), 1),
                .solid("M56 0.5L61 12.5L51 12.5Z"), .solid("M111.5 56L99.5 61L99.5 51Z"), .solid("M56 111.500L51 99.500L61 99.500Z"),
                .solid("M0.5 56L12.5 51L12.5 61Z"),
                .bent("ROUND THE WORLD", radius: 32.4, size: 11, top: true), .bent("ALL 23 MAPS", radius: 39.6, size: 10, top: false),
                .solid("M56 35L60.5 51.500L51.5 51.500Z"), .words("{date}", x: 56, y: 63, size: 8.6)
            ]),

        Stamp(
            id: "first", title: "First flag", task: "Colour a flag from memory. No peeking.", ink: .green, page: 6, width: 80, height: 98,
            low: Place(173.2, 96, 5.9), tall: Place(277.6, 124.8, 5.8),
            marks: [
                .line("M7 1.5L73 1.5L78.5 7L78.5 91L73 96.5L7 96.5L1.5 91L1.5 7Z", 2.6),
                .line("M24 45L24 11", 2.6), .solid("M25 12C34 7 41 17 57 11.5L57 32C41 37.5 34 27.5 25 32.5Z"),
                .words("FIRST FLAG", x: 40, y: 62, size: 15.5), .line("M10 67L70 67", 0.9),
                .words("FROM MEMORY", x: 40, y: 77.5, size: 9.6), .words("{date}", x: 40, y: 89, size: 9)
            ]),
        Stamp(
            id: "continents", title: "Six continents", task: "Colour a flag from every continent, all from memory.", ink: .blue, page: 6,
            width: 106, height: 106,
            low: Place(282, 104, -4.7), tall: Place(259.7, 344.6, -5.2),
            marks: [
                .line(ring(53, 53, 51.4), 2.6), .line(ring(53, 53, 34.5), 1.4),
                .bent("SIX CONTINENTS", radius: 38.6, size: 12.5, top: true), .bent("{date}", radius: 47, size: 10.5, top: false),
                .line(
                    oval(53, 53, 13, 34.5) + "M53 18.5L53 87.5M18.5 53L87.5 53M24.5 34C40 42 66 42 81.5 34M24.5 72C40 64 66 64 81.5 72", 1.2
                )
            ]),
        Stamp(
            id: "fifty", title: "Fifty flags", task: "Colour 50 flags from memory.", ink: .violet, page: 6, width: 98, height: 86,
            low: Place(68.2, 88.8, -8.4), tall: Place(93.8, 365.5, 2.2),
            marks: [
                .line(sides(6, 49, 43, 48, 0), 2.6), .line(sides(6, 49, 43, 43.6, 0), 0.9),
                .words("FROM MEMORY", x: 49, y: 20.5, size: 8), .words("50", x: 49, y: 54, size: 42),
                .words("FLAGS", x: 49, y: 66, size: 12), .words("{date}", x: 49, y: 76, size: 8.6)
            ]),
        Stamp(
            id: "cards", title: "Known by sight", task: "Learn 25 flags by heart in Name That Flag: three right in a row for each.",
            ink: .black, page: 6, width: 104, height: 84,
            low: Place(273.1, 220.4, 9), tall: Place(141.5, 219.7, -2.2),
            marks: [
                .line("M88 70L102.5 70L102.5 1.5L18 1.5L18 13", 1.6), .line("M1.5 14.5L87 14.5L87 82.5L1.5 82.5Z", 2.6),
                .words("25", x: 44, y: 51, size: 36), .words("KNOWN BY SIGHT", x: 44, y: 63, size: 11),
                .words("{date}", x: 44, y: 75, size: 9)
            ]),
        Stamp(
            id: "maker", title: "Flag maker", task: "Invent a flag in New Nation and save it.", ink: .green, page: 6, width: 112,
            height: 80,
            low: Place(128.3, 211.3, 2.2), tall: Place(118.2, 97.3, -8.5),
            marks: [
                .line("M3 1L3 79", 3.6), .line("M8 6L110 6L95 36L110 66L8 66Z", 2.6),
                .words("NEW NATION", x: 50, y: 20, size: 10), .words("FLAG MAKER", x: 51.5, y: 41, size: 16.2),
                .words("{date}", x: 50, y: 56, size: 9.4)
            ])
    ]

    static func find(_ id: String) -> Stamp? { all.first { $0.id == id } }

    /// What to call stamps that have just been earned.
    static func heading(_ new: [String]) -> String {
        new.contains(prize) ? "Top prize" : new.count > 1 ? "\(new.count) new stamps" : "New stamp"
    }

    /// The emblem on the front of the passport, 120 by 120: a flag on its hoist, over the lines of a globe.
    static let crest: [Mark] = [
        .line(ring(60, 60, 57), 2.4), .line(ring(60, 60, 51.5), 0.9),
        .line(
            "M12 78C34 68 86 68 108 78M23 95C42 86 78 86 97 95M60 71L60 111M46 71.500C38 84 36 97 39 107M74 71.500C82 84 84 97 81 107", 1.1),
        .line("M42 74L42 19", 3), .solid(ring(42, 16, 2.6)),
        .line("M44 23C55 17 65 29 90 22L82 36L90 50C65 57 55 45 44 51", 2.4), .solid("M44 25.500L61 37L44 48.500Z")
    ]

    /// What The Gauntlet makes of people: it has got hold of a flag, and it is never letting go.
    private static let beast: [Mark] = [
        .line("M95 6L95 124", 3.6), .solid("M91.4 6C91.4 4 93 2.4 95 2.4C97 2.4 98.6 4 98.6 6C98.6 8 97 9.6 95 9.6C93 9.6 91.4 8 91.4 6Z"),
        .solid(
            "M97 11C97 11 100.2 12.7 101.8 13.3C103.3 13.8 104.9 14.3 106.5 14.4C108.1 14.6 109.7 14.4 111.3 14C112.8 13.6 114.4 12.9 116 12.2C117.6 11.5 119.2 10.5 120.8 9.8C122.3 9.1 123.9 8.3 125.5 8C127.1 7.6 128.7 7.4 130.3 7.6C131.8 7.7 135 8.8 135 8.8C135 8.8 135 33.8 135 33.8C135 33.8 131.8 32.7 130.3 32.6C128.7 32.4 127.1 32.6 125.5 33C123.9 33.3 122.3 34.1 120.8 34.8C119.2 35.5 117.6 36.5 116 37.2C114.4 37.9 112.8 38.6 111.3 39C109.7 39.4 108.1 39.6 106.5 39.5C104.9 39.3 103.3 38.8 101.8 38.3C100.2 37.7 97 36 97 36C97 36 97 11 97 11Z"
        ),
        .solid(
            "M125.5 38C125.5 33.9 128.9 30.5 133 30.5C137.1 30.5 140.5 33.9 140.5 38C140.5 42.1 137.1 45.5 133 45.5C128.9 45.5 125.5 42.1 125.5 38Z",
            out: true),
        .solid(
            "M130.5 26.5C130.5 23.2 133.2 20.5 136.5 20.5C139.8 20.5 142.5 23.2 142.5 26.5C142.5 29.8 139.8 32.5 136.5 32.5C133.2 32.5 130.5 29.8 130.5 26.5Z",
            out: true),
        .solid(
            "M117 41C117 38 119.5 35.5 122.5 35.5C125.5 35.5 128 38 128 41C128 44 125.5 46.5 122.5 46.5C119.5 46.5 117 44 117 41Z",
            out: true),
        .solid(
            "M111 30.6C107.7 27.6 104.1 25.3 104.1 21.9C104.1 17.7 109.2 17.1 111 21.2C112.8 17.1 117.9 17.7 117.9 21.9C117.9 25.3 114.3 27.6 111 30.6Z",
            out: true),
        .solid(
            "M52 40C53.3 39.9 57.4 42.7 57.4 42.7C57.4 42.7 60 40.7 61.5 41.3C62.9 41.8 69.1 47.3 69.1 47.3C69.1 47.3 69 44.2 70.3 45C71.6 45.7 80.3 53.5 80.3 53.5C80.3 53.5 77.1 50.1 78 50.8C78.9 51.6 87.5 59.9 87.5 59.9C87.5 59.9 82.9 57.1 84.1 58.6C85.3 60 97.3 72.1 97.3 72.1C97.3 72.1 88.1 66.7 88.1 67.6C88.2 68.6 98 80.1 98 80.1C98 80.1 89.5 75.9 89.9 77.5C90.3 79.1 101.3 93.5 101.3 93.5C101.3 93.5 89.3 85.8 89.3 87.5C89.4 89.2 101.9 107.8 101.9 107.8C101.9 107.8 86.9 95.6 86.4 97C85.8 98.5 97.4 119.9 97.4 119.9C97.4 119.9 81.9 103.7 81.3 105.5C80.6 107.3 92 134.9 92 134.9C92 134.9 75.5 110.8 74.3 112.4C73.2 113.9 82.3 147.8 82.3 147.8C82.3 147.8 67.9 117.2 66 117.2C64.1 117.2 66.7 147.5 66.7 147.5C66.7 147.5 58.5 120.5 56.8 119.7C55 118.9 52 140.9 52 140.9C52 140.9 48.8 119.8 47.2 119.7C45.6 119.5 38.8 139.5 38.8 139.5C38.8 139.5 39.5 117.6 38 117.2C36.5 116.8 25.9 136.3 25.9 136.3C25.9 136.3 31.3 112.6 29.7 112.4C28 112.1 12.2 134.5 12.2 134.5C12.2 134.5 23.3 107.3 22.7 105.5C22.1 103.7 7 119.4 7 119.4C7 119.4 17.8 98.9 17.6 97C17.5 95.2 5.8 103.7 5.8 103.7C5.8 103.7 15.8 87.9 14.7 87.5C13.5 87 -4 100 -4 100C-4 100 13.1 79.7 14.1 77.5C15 75.3 3.9 81.9 3.9 81.9C3.9 81.9 15.1 69.2 15.9 67.6C16.7 66.1 10.6 68.8 10.6 68.8C10.6 68.8 19.3 59.6 19.9 58.6C20.5 57.6 15.7 60.5 15.7 60.5C15.7 60.5 25.1 51.6 26 50.8C26.9 50.1 23.2 54.1 23.2 54.1C23.2 54.1 32.3 45.8 33.7 45C35.1 44.1 34.9 47.3 34.9 47.3C34.9 47.3 41.2 41.7 42.5 41.3C43.9 40.8 46.5 43.3 46.5 43.3C46.5 43.3 50.7 40.1 52 40Z"
        ),
        .line("M42.1 117.2C41.8 118.1 40.7 120.9 40.3 122.6C39.8 124.2 39.6 126.2 39.5 127", 1.15, out: true),
        .line("M46.6 117.2C46.5 117.9 45.8 120.1 45.6 121.3C45.4 122.6 45.2 124.1 45.2 124.7", 1.15, out: true),
        .line("M52 117.2C52 118.2 52 121.2 52 122.9C52 124.6 52 126.7 52 127.5", 1.15, out: true),
        .line("M57.5 117.2C57.7 118 58.3 120.6 58.5 122.1C58.8 123.6 58.9 125.4 59 126.1", 1.15, out: true),
        .line("M61.7 117.2C62 118.2 63.1 121.5 63.5 123.3C63.9 125.1 64.1 127.5 64.3 128.3", 1.15, out: true),
        .solid(
            "M37 48C37 48 20 44 20 44C20 44 31.8 40 32 38C32.2 36 22 24 22 24C22 24 38.1 35 40 34C41.9 33 41 14 41 14C41 14 48 32.5 50 33C52 33.5 61 19 61 19C61 19 58.5 34.1 60 35C61.5 35.9 76 28 76 28C76 28 68.3 39.5 69 41C69.7 42.5 83 43 83 43C83 43 68 52 68 52C68 52 37 48 37 48Z"
        ),
        .line(
            "M21.5 61C21.5 51.9 28.9 44.5 38 44.5C47.1 44.5 54.5 51.9 54.5 61C54.5 70.1 47.1 77.5 38 77.5C28.9 77.5 21.5 70.1 21.5 61Z",
            1.5, out: true),
        .solid("M23 61C23 52.7 29.7 46 38 46C46.3 46 53 52.7 53 61C53 69.3 46.3 76 38 76C29.7 76 23 69.3 23 61Z"),
        .solid("M23 61C23 52.7 29.7 46 38 46C46.3 46 53 52.7 53 61C53 69.3 46.3 76 38 76C29.7 76 23 69.3 23 61Z", out: true),
        .solid("M58.5 58C58.5 51.6 63.2 46.5 69 46.5C74.8 46.5 79.5 51.6 79.5 58C79.5 64.3 74.8 69.5 69 69.5C63.2 69.5 58.5 64.3 58.5 58Z"),
        .solid(
            "M58.5 58C58.5 51.6 63.2 46.5 69 46.5C74.8 46.5 79.5 51.6 79.5 58C79.5 64.3 74.8 69.5 69 69.5C63.2 69.5 58.5 64.3 58.5 58Z",
            out: true),
        .solid("M38.7 65C38.7 63.2 40.2 61.7 42 61.7C43.8 61.7 45.3 63.2 45.3 65C45.3 66.8 43.8 68.3 42 68.3C40.2 68.3 38.7 66.8 38.7 65Z"),
        .solid("M63.5 53C63.5 51.6 64.6 50.5 66 50.5C67.4 50.5 68.5 51.6 68.5 53C68.5 54.4 67.4 55.5 66 55.5C64.6 55.5 63.5 54.4 63.5 53Z"),
        .line(
            "M35.8 65C35.8 61.6 38.6 58.8 42 58.8C45.4 58.8 48.2 61.6 48.2 65C48.2 68.4 45.4 71.2 42 71.2C38.6 71.2 35.8 68.4 35.8 65Z", 0.9
        ),
        .line(
            "M61.4 53C61.4 50.5 63.5 48.4 66 48.4C68.5 48.4 70.6 50.5 70.6 53C70.6 55.5 68.5 57.6 66 57.6C63.5 57.6 61.4 55.5 61.4 53Z", 0.8
        ),
        .line(
            "M23.5 57L28 58.5L30 56.5L34 59M24.5 67.5L29 66L31.5 68L35 66.5M34 46.7L35 51L33.5 53L36 57M47 49L45 52.5L46.5 55L44 58M51.5 70L48.5 69M36 75.5L37.5 71.5",
            0.9),
        .line("M79 60L75.5 58.5L73.5 60L71 57.5M70 69L70.5 65L68.5 63L69 60M60.5 64L63 61.5", 0.8),
        .line("M23 77C28 84 44 85 51 78.5", 1.4, out: true),
        .line("M27 82.5C32 87.5 42 88 47 84.5", 1.4, out: true), .line("M60 73C64 77.5 74 76.5 78.5 71", 1.4, out: true),
        .line("M21 50C24 43 33 39 44 42", 2.6, out: true),
        .line("M57 44C63 40.5 72 41 79 47", 2.6, out: true),
        .solid("M22 88C30 94 40 90 50 91C62 92 70 86 82 80C86 98 74 117 52 117C33 117 21 106 22 88Z"),
        .line("M22 88C30 94 40 90 50 91C62 92 70 86 82 80C86 98 74 117 52 117C33 117 21 106 22 88Z", 2, out: true),
        .solid("M25 90.5L32 92.5L29 101Z", out: true),
        .solid("M33.5 92.5L41 91.5L38 107Z", out: true), .solid("M51 91.8L57.5 91.5L55 98.5Z", out: true),
        .solid("M59 91L67 88.5L65 104Z", out: true), .solid("M74 85L80.5 82L79 92Z", out: true),
        .solid("M29 109L31 101.5L35 112.8Z", out: true), .solid("M60 115.3L62.5 106.5L67 113Z", out: true),
        .solid("M69 112L73 101L75 107.5Z", out: true),
        .line("M39 103C45 99 53 100 57 104C58 110 56 117 54.5 122C53 129 41 129 40 122C39 115 38 109 39 103Z", 3, out: true),
        .solid("M39 103C45 99 53 100 57 104C58 110 56 117 54.5 122C53 129 41 129 40 122C39 115 38 109 39 103Z"),
        .line("M48 104.5C49 110 47.5 115 47.5 120", 1.4, out: true),
        .solid("M29 114.8C29.8 117.9 31.6 119.4 31.6 121C31.6 124.5 26.4 124.5 26.4 121C26.4 119.4 28.2 117.9 29 114.8Z", out: true),
        .solid("M65 116.7C65.6 119.1 67 120.3 67 121.5C67 124.2 63 124.2 63 121.5C63 120.3 64.4 119.1 65 116.7Z", out: true),
        .line(
            "M74 79C76.3 75.3 81.8 76.3 86 76C90.2 75.7 95.6 76.2 99 77C102.4 77.8 105.5 79.8 106.5 81C107.5 82.3 104.8 83.3 105 84.5C105.2 85.7 107.5 86.9 107.5 88C107.5 89.1 105.8 89.8 105 91C104.3 92.2 104.8 94.5 103 95C101.2 95.5 96.2 93.2 94 94C91.8 94.8 90 100 90 100C90 100 87.5 93.8 86 94C84.5 94.2 81 101 81 101C81 101 78.5 94.5 77 94C75.5 93.5 72 98 72 98C72 98 71.7 82.7 74 79Z",
            3.2, out: true),
        .solid(
            "M74 79C76.3 75.3 81.8 76.3 86 76C90.2 75.7 95.6 76.2 99 77C102.4 77.8 105.5 79.8 106.5 81C107.5 82.3 104.8 83.3 105 84.5C105.2 85.7 107.5 86.9 107.5 88C107.5 89.1 105.8 89.8 105 91C104.3 92.2 104.8 94.5 103 95C101.2 95.5 96.2 93.2 94 94C91.8 94.8 90 100 90 100C90 100 87.5 93.8 86 94C84.5 94.2 81 101 81 101C81 101 78.5 94.5 77 94C75.5 93.5 72 98 72 98C72 98 71.7 82.7 74 79Z"
        ),
        .solid("M105.5 77.7L114 82.8L105.5 82.3Z"), .solid("M107 84.2L116.5 89.3L107 88.8Z"), .solid("M104.5 90.2L113 95.3L104.5 94.8Z"),
        .line("M105.5 77L105.5 83M107 83.5L107 89.5M104.5 90L104.5 95", 1, out: true),
        .line("M104 83.4L97 84M104 89.6L97 89.2", 1.1, out: true),
        .line(
            "M74 100C76.3 96.3 81.8 97.3 86 97C90.2 96.7 95.6 97.2 99 98C102.4 98.8 105.5 100.8 106.5 102C107.5 103.3 104.8 104.3 105 105.5C105.2 106.7 107.5 107.9 107.5 109C107.5 110.1 105.8 110.8 105 112C104.3 113.2 104.8 115.5 103 116C101.2 116.5 96.2 114.2 94 115C91.8 115.8 90 121 90 121C90 121 87.5 114.8 86 115C84.5 115.2 81 122 81 122C81 122 78.5 115.5 77 115C75.5 114.5 72 119 72 119C72 119 71.7 103.7 74 100Z",
            3.2, out: true),
        .solid(
            "M74 100C76.3 96.3 81.8 97.3 86 97C90.2 96.7 95.6 97.2 99 98C102.4 98.8 105.5 100.8 106.5 102C107.5 103.3 104.8 104.3 105 105.5C105.2 106.7 107.5 107.9 107.5 109C107.5 110.1 105.8 110.8 105 112C104.3 113.2 104.8 115.5 103 116C101.2 116.5 96.2 114.2 94 115C91.8 115.8 90 121 90 121C90 121 87.5 114.8 86 115C84.5 115.2 81 122 81 122C81 122 78.5 115.5 77 115C75.5 114.5 72 119 72 119C72 119 71.7 103.7 74 100Z"
        ),
        .solid("M105.5 98.7L114 103.8L105.5 103.3Z"), .solid("M107 105.2L116.5 110.3L107 109.8Z"),
        .solid("M104.5 111.2L113 116.3L104.5 115.8Z"),
        .line("M105.5 98L105.5 104M107 104.5L107 110.5M104.5 111L104.5 116", 1, out: true),
        .line("M104 104.4L97 105M104 110.6L97 110.2", 1.1, out: true),
        .solid("M18 124L118 124L118 177L18 177Z", out: true), .solid("M2 130L23 130L23 149L2 149L8 139.5Z"),
        .solid("M134 130L113 130L113 149L134 149L128 139.5Z"),
        .solid("M12.6 122.6L123.4 122.6L123.4 144.4L12.6 144.4Z", out: true), .solid("M14 124L122 124L122 143L14 143Z"),
        .words("FLAG SHAGGER", x: 68, y: 139.8, size: 17.5, out: true),
        .words("{time}", x: 68, y: 165, size: 22), .words("{date}", x: 68, y: 176, size: 9)
    ]

    // MARK: Stamps for maps

    /// What the stamp of a map looks like. They all have its name, the best time and the day.
    private enum Look { case ring, oval, octagon, hexagon, diamond, plate, ticket, arch, shield }

    private static func map(_ id: String, _ name: String, _ look: Look, _ ink: Ink, _ page: Int, _ low: Place, _ tall: Place) -> Stamp {
        let title = Region.all.first { $0.id == id }!.name, w: Double, h: Double, marks: [Mark]
        switch look {
        case .ring:
            (w, h) = (100, 100)
            marks = [
                .line(ring(50, 50, 48.4), 2.6), .line(ring(50, 50, 33), 1), .bent(name, radius: 37, size: 12, top: true),
                .bent("ORIENTEERING", radius: 43.4, size: 8.4, top: false),
                .words("{time}", x: 50, y: 56, size: 25), .words("{date}", x: 50, y: 67.5, size: 8.8)
            ]
        case .oval:
            (w, h) = (120, 86)
            marks = [
                .line(oval(60, 43, 58.6, 41.6), 2.6), .line(oval(60, 43, 54, 37), 0.9), .words(name, x: 60, y: 26.5, size: 11),
                .line("M14 31.5L106 31.5M14 60L106 60", 0.9),
                .words("{time}", x: 60, y: 55.5, size: 28), .words("{date}", x: 60, y: 71, size: 9.4)
            ]
        case .octagon:
            (w, h) = (98, 98)
            marks = [
                .line(sides(8, 49, 49, 51, 22.5), 2.6), .line(sides(8, 49, 49, 46.5, 22.5), 0.9), .words(name, x: 49, y: 25, size: 12),
                .line("M7 32L91 32M7 66L91 66", 0.9),
                .words("{time}", x: 49, y: 60, size: 31), .words("{date}", x: 49, y: 78, size: 9.4)
            ]
        case .hexagon:
            (w, h) = (106, 92)
            marks = [
                .line(sides(6, 53, 46, 51.6, 0), 2.6), .line(sides(6, 53, 46, 46.8, 0), 0.9), .words(name, x: 53, y: 25, size: 12.5),
                .words("{time}", x: 53, y: 55, size: 30), .words("{date}", x: 53, y: 69, size: 9.4)
            ]
        case .diamond:
            (w, h) = (118, 118)
            marks = [
                .line("M59 2L116 59L59 116L2 59Z", 2.6), .line("M59 9L109 59L59 109L9 59Z", 0.9), .words(name, x: 59, y: 42, size: 12.5),
                .words("{time}", x: 59, y: 70, size: 30), .words("{date}", x: 59, y: 83, size: 9.4)
            ]
        case .plate:
            (w, h) = (116, 78)
            marks = [
                .line("M1.5 1.5L114.5 1.5L114.5 76.500L1.5 76.500Z", 2.8), .solid("M6 58L110 58L110 72L6 72Z"),
                .words(name, x: 58, y: 18.5, size: 13), .line("M10 23.500L106 23.5", 0.9),
                .words("{time}", x: 58, y: 52, size: 31), .words("{date}", x: 58, y: 69, size: 10.5, out: true)
            ]
        case .ticket:
            (w, h) = (118, 74)
            // A bite out of each side, as from a ticket.
            marks = [
                .line(
                    "M8 1.500L110 1.500C110 5.5 113 8.5 116.5 8.500L116.5 65.500C113 65.5 110 68.5 110 72.500L8 72.500C8 68.5 5 65.5 1.5 65.500L1.5 8.500C5 8.5 8 5.5 8 1.500Z",
                    2.6),
                .words(name, x: 59, y: 19, size: 13.5), .line("M12 25L106 25M12 55L106 55", 0.9),
                .words("{time}", x: 59, y: 50.5, size: 28), .words("{date}", x: 59, y: 66.5, size: 9.6)
            ]
        case .arch:
            (w, h) = (100, 104)
            marks = [
                .line("M1.5 102.500L1.5 50C1.5 23.2 23.2 1.5 50 1.500C76.8 1.5 98.5 23.2 98.5 50L98.5 102.500Z", 2.6),
                .line("M17 80L17 50C17 31.8 31.8 17 50 17C68.2 17 83 31.8 83 50L83 80Z", 0.9),
                .bent(name, radius: 36.5, size: 12.5, top: true),
                .words("{time}", x: 50, y: 67, size: 27), .words("{date}", x: 50, y: 95, size: 11)
            ]
        case .shield:
            (w, h) = (96, 104)
            marks = [
                .line("M1.5 6C18 9 34 7 48 1.500C62 7 78 9 94.5 6L94.5 56C94.5 80 74 94 48 102.500C22 94 1.5 80 1.5 56Z", 2.6),
                .solid("M6.5 12C20 14 35 12.5 48 7.500C61 12.5 76 14 89.5 12L89.5 32L6.5 32Z"),
                .words(name, x: 48, y: 27, size: 13, out: true), .words("{time}", x: 48, y: 63, size: 31),
                .words("{date}", x: 48, y: 77, size: 9.4)
            ]
        }
        return Stamp(
            id: id, title: title, task: "Finish the \"\(title)\" map in Orienteering.", ink: ink, page: page, width: w, height: h, low: low,
            tall: tall, marks: marks)
    }

    // Shapes, in the few path commands that both versions read.

    private static func n(_ v: Double) -> String { String((v * 100).rounded() / 100) }

    private static func oval(_ x: Double, _ y: Double, _ a: Double, _ b: Double) -> String {
        let k = 0.5523, p = a * k, q = b * k
        return
            "M\(n(x - a)) \(n(y))C\(n(x - a)) \(n(y - q)) \(n(x - p)) \(n(y - b)) \(n(x)) \(n(y - b))C\(n(x + p)) \(n(y - b)) \(n(x + a)) \(n(y - q)) \(n(x + a)) \(n(y))"
            + "C\(n(x + a)) \(n(y + q)) \(n(x + p)) \(n(y + b)) \(n(x)) \(n(y + b))C\(n(x - p)) \(n(y + b)) \(n(x - a)) \(n(y + q)) \(n(x - a)) \(n(y))Z"
    }
    private static func ring(_ x: Double, _ y: Double, _ r: Double) -> String { oval(x, y, r, r) }

    private static func sides(_ count: Int, _ x: Double, _ y: Double, _ r: Double, _ turn: Double) -> String {
        (0..<count).map { i in
            let a = (turn + 360 / Double(count) * Double(i)) * .pi / 180
            return (i == 0 ? "M" : "L") + "\(n(x + r * cos(a))) \(n(y + r * sin(a)))"
        }.joined() + "Z"
    }

    // A flag in blue, yellow and red, 45 by 29: its three bands, and the lines and dots that stand for the colours.

    private static func bands(x: Double) -> String {
        "M\(n(x)) 19L\(n(x + 45)) 19L\(n(x + 45)) 48L\(n(x)) 48Z" + [15, 30].map { "M\(n(x + $0)) 19L\(n(x + $0)) 48" }.joined()
    }
    private static func engraving(x: Double, blue: Int) -> String {
        let across = (0..<blue).map { i in
            let y = n(19 + 29 * (Double(i) + 0.5) / Double(blue))
            return "M\(n(x)) \(y)L\(n(x + 15)) \(y)"
        }
        let dots = (0..<15).map { ring(x + 18.8 + Double($0 % 3) * 3.7, 22.3 + Double($0 / 3) * 5.6, 0.4) }
        let upright = (0..<4).map { "M\(n(x + 33 + Double($0) * 3)) 19L\(n(x + 33 + Double($0) * 3)) 48" }
        return (across + dots + upright).joined()
    }

    /// The same shape `k` times as large, and moved.
    private static func scaled(_ d: String, _ k: Double, x: Double, y: Double) -> String {
        var across = false
        return d.replacing(#/-?[\d.]+/#) { number in
            across.toggle()
            return n(Double(number.output)! * k + (across ? x : y))
        }
    }

    private static func wave(from a: Double, to b: Double, y: Double, high: Double) -> String {
        let w = (b - a) / 2
        return "M\(n(a)) \(n(y))"
            + (0..<2).map { i in
                let x = a + Double(i) * w
                return "C\(n(x + w * 0.3)) \(n(y - high * 2)) \(n(x + w * 0.7)) \(n(y + high * 2)) \(n(x + w)) \(n(y))"
            }.joined()
    }
}
