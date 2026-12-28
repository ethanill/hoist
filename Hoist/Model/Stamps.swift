import Foundation

/// A stamp to collect in the passport: what it is for, how it looks, and where it goes on its page.
/// The web version gets all of this from here, except the rules, which `web/js/stamps.js` repeats.
struct Stamp: Identifiable, Sendable {
    /// Gold is foil and not ink, and is for the top prize alone.
    enum Ink: String, Sendable, CaseIterable { case blue, green, red, violet, black, gold }

    /// The parts of a stamp's picture. `{time}` and `{date}` are filled in when it is drawn.
    enum Mark: Sendable {
        case line(String, Double)
        /// `out` clears a space in what is already there.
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

    /// How large it is on its page. The other stamps for Flaggle make room for the top prize.
    var fit: Double { ink == .gold ? 1.2 : page == 0 ? 0.95 : 1 }

    /// They come in pairs, side by side, so it opens at Flaggle and Orienteering. That has a stamp for every map, and so the most pages.
    static let pages = ["Flaggle", "Orienteering: Europe", "Orienteering: Asia", "Orienteering: Africa", "Orienteering: Americas and oceans", "The other games"]
    /// Pages are 350 across. Stamps are drawn larger on the high ones, which have more room.
    static let pageWidth = 350.0, lowHeight = 292.0, tallHeight = 440.0, tallScale = 1.26
}

// MARK: - The rules

extension Stamp {
    /// Everything the rules look at. A round of Flaggle and a run of look-alikes leave nothing behind but their stamps, so they are passed in as they end.
    /// `routes` are the maps of Orienteering that have been finished, and `cleanRoutes` those without a mistake.
    struct Done {
        var painted: Set<String> = []
        var known = 0, designs = 0
        var best: [Difficulty: Score] = [:]
        var round: (level: Difficulty, score: Score)?
        var run = 0
        var routes: Set<String> = [], cleanRoutes: Set<String> = []

        var continents: Int { Set(painted.compactMap { Atlas.shared.find($0)?.continent }).count }
    }

    /// The stamps that have been earned, in the order of the passport.
    static func due(_ d: Done) -> [String] {
        let rounds = d.best.map { (level: $0.key, score: $0.value) } + (d.round.map { [$0] } ?? [])
        return all.map(\.id).filter { id in
            switch id {
            case "prize": rounds.contains { $0.level == .hard }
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
            case "straight": !d.cleanRoutes.isEmpty
            case "world": Region.all.allSatisfy { d.routes.contains($0.id) }
            default: d.routes.contains(id) // the stamp of a map has its name
            }
        }
    }

    /// How far along the reader is with a stamp that takes a while.
    static func soFar(_ id: String, _ d: Done) -> String? {
        switch id {
        case "continents": "\(d.continents) of 6 so far."
        case "fifty": "\(min(d.painted.count, 50)) of 50 so far."
        case "cards": "\(min(d.known, 25)) of 25 so far."
        case "easy", "medium", "hard": "Your best time gets stamped here."
        case "world": "\(d.routes.count) of \(Region.all.count) so far."
        default: Region.all.contains { $0.id == id } ? "Your best time gets stamped here." : nil
        }
    }
}

// MARK: - The stamps

extension Stamp {
    /// The top prize comes first, wherever stamps are listed.
    static let all: [Stamp] = [
        Stamp(id: "prize", title: "Flag Shagger", task: "The top prize, for the truly devoted. Finish Flaggle on Hard, however long it takes.", ink: .gold, page: 0, width: 124, height: 152,
              low: Place(171.8, 190.6, -3), tall: Place(100.8, 150.1, 4.5), marks: [
                // A rosette: two tails, a frilled disc with its name round the rim, and two flags that have taken to each other.
                .solid("M32.7 117.2C40 121 49 123.8 57.6 124.3L49 151.5L38.5 141.5L22 147Z"), .solid("M91.3 117.2C84 121 75 123.8 66.4 124.3L75 151.5L85.5 141.5L102 147Z"),
                .solid(frill(26, 62, 62, 60.6, 3)), .solid(ring(62, 62, 40.5), out: true), .line(ring(62, 62, 38), 1.1),
                .bent("FLAG SHAGGER", radius: 44.6, size: 16, top: true, out: true), .bent("TOP PRIZE", radius: 54.4, size: 11.5, top: false, out: true),
                .solid("M62 41.5C58 37.5 53.5 34.5 53.5 30.8C53.5 26.4 59.8 25.4 62 29.8C64.2 25.4 70.5 26.4 70.5 30.8C70.5 34.5 66 37.5 62 41.5Z"),
                .line("M46 81L35 45", 2.4), .solid("M35.5 46C42 41 50 50 60.5 45.5L64.5 60.5C55 65 47 56.5 40.3 61.500Z"),
                .line("M78 81L89 45", 2.4), .line("M88.5 46C82 41 74 50 63.5 45.500L59.5 60.500C69 65 77 56.5 83.7 61.500Z", 1.5),
                .words("{date}", x: 62, y: 93, size: 8.6)]),
        Stamp(id: "easy", title: "Easy", task: "Match all 10 flags on Easy.", ink: .blue, page: 0, width: 98, height: 98,
              low: Place(54.5, 129.5, 11.8), tall: Place(282.3, 373.3, 11.7), marks: [
                .line(ring(49, 49, 47.4), 2.6), .line(ring(49, 49, 31.5), 1),
                .bent("FLAGGLE", radius: 35.4, size: 12.5, top: true), .bent("EASY", radius: 44, size: 12.5, top: false),
                .solid(ring(9.5, 49, 1.7)), .solid(ring(88.5, 49, 1.7)),
                .words("{time}", x: 49, y: 55, size: 25), .words("{date}", x: 49, y: 66.5, size: 8.8)]),
        Stamp(id: "medium", title: "Medium", task: "Match all 25 flags on Medium.", ink: .green, page: 0, width: 98, height: 98,
              low: Place(57.6, 234.4, -12.4), tall: Place(73.1, 333.7, -9.9), marks: [
                .line(sides(8, 49, 49, 51, 22.5), 2.6), .line(sides(8, 49, 49, 46.5, 22.5), 0.9),
                .words("FLAGGLE", x: 49, y: 22, size: 12), .line("M10 27L88 27M10 71L88 71", 0.9),
                .words("{time}", x: 49, y: 54, size: 31), .words("{date}", x: 49, y: 66, size: 9), .words("MEDIUM", x: 49, y: 84, size: 12)]),
        Stamp(id: "hard", title: "Hard", task: "Match all 25 flags on Hard.", ink: .red, page: 0, width: 116, height: 84,
              low: Place(279.6, 78.7, -4.2), tall: Place(267.6, 183.5, 4.6), marks: [
                .line("M8 1.5L108 1.5L114.5 8L114.5 76L108 82.5L8 82.5L1.5 76L1.5 8Z", 3), .solid("M6.5 6.5L109.5 6.5L109.5 24L6.5 24Z"),
                .words("FLAGGLE", x: 58, y: 19.8, size: 13.5, out: true), .words("{time}", x: 58, y: 57, size: 38),
                .words("HARD", x: 25, y: 74, size: 14), .words("{date}", x: 79, y: 73.5, size: 10)]),
        Stamp(id: "clean", title: "No mistakes", task: "Finish any round of Flaggle without a single mistake.", ink: .violet, page: 0, width: 112, height: 74,
              low: Place(287.8, 247.9, -4.2), tall: Place(218.8, 281.2, -7.8), marks: [
                .line(oval(56, 37, 54.6, 35.6), 2.6), .line(oval(56, 37, 50, 31), 0.9),
                .line("M47 18.5L53.5 25L66 11.5", 3.4), .words("NO MISTAKES", x: 56, y: 44, size: 17), .words("{date}", x: 56, y: 56, size: 9)]),
        Stamp(id: "minute", title: "Under a minute", task: "Finish Easy in under a minute, penalties included.", ink: .black, page: 0, width: 116, height: 76,
              low: Place(136.8, 67.2, -9.1), tall: Place(262.7, 77.2, -7.9), marks: [
                .line(ring(38, 38, 36.4), 2.4), .line(ring(38, 38, 32.4), 0.9),
                .words("UNDER", x: 38, y: 25, size: 10), .words("1:00", x: 38, y: 47, size: 25), .words("{date}", x: 38, y: 58.5, size: 8.4),
                .line((0..<5).map { wave(from: 76, to: 115, y: 14 + Double($0) * 12, high: 3) }.joined(), 1.9)]),
        Stamp(id: "close", title: "Last chance", task: "Finish a round of Flaggle with just one chance to spare.", ink: .red, page: 0, width: 104, height: 94,
              low: Place(306.6, 163.4, 16), tall: Place(159.8, 371.9, 4.4), marks: [
                .line("M52 3L102 91L2 91Z", 2.8), .line("M52 13L93.5 86L10.5 86Z", 0.9),
                .words("1", x: 52, y: 58, size: 32), .words("CHANCE LEFT", x: 52, y: 71, size: 9.8), .words("{date}", x: 52, y: 81.5, size: 9)]),

        // Orienteering. A passport is stamped for the places it has been, so there is one for every map.
        map("western-europe", "WESTERN EUROPE", .ring, .blue, 1, Place(65.7, 132.1, -8.5), Place(114.1, 357.3, -7.7)),
        map("central-europe", "CENTRAL EUROPE", .plate, .red, 1, Place(72.9, 229.5, 4.4), Place(114.6, 234.5, -9.4)),
        map("baltic", "THE BALTIC", .hexagon, .green, 1, Place(286.3, 231, -5), Place(264.1, 212.6, -4.6)),
        map("balkans", "BALKANS", .diamond, .violet, 1, Place(196.8, 193.2, -15.7), Place(252.4, 357.8, 15.8)),
        map("mediterranean", "MEDITERRANEAN", .oval, .black, 1, Place(168.1, 79.3, -8.8), Place(228.4, 91.1, -5)),
        map("black-sea", "THE BLACK SEA", .arch, .blue, 1, Place(288.2, 106.3, 5.8), Place(78.1, 103, -4.5)),

        map("levant", "THE LEVANT", .arch, .red, 2, Place(61, 133.6, -7.5), Place(88.7, 349.1, -11.7)),
        map("arabia", "ARABIA", .octagon, .black, 2, Place(287.8, 90.7, -5.3), Place(250.4, 243, -9.1)),
        map("central-asia", "CENTRAL ASIA", .ticket, .violet, 2, Place(72.6, 230.9, -6.9), Place(114.5, 91.8, -6.5)),
        map("south-asia", "SOUTH ASIA", .shield, .green, 2, Place(190.2, 188.7, 4.6), Place(263.9, 110, 12.4)),
        map("southeast-asia", "SOUTHEAST ASIA", .ring, .red, 2, Place(287.9, 227.4, -9.9), Place(93.5, 215.6, 14.7)),
        map("east-asia", "EAST ASIA", .plate, .blue, 2, Place(169.5, 85.7, -11.2), Place(258.7, 371.6, 4)),

        map("north-africa", "NORTH AFRICA", .ticket, .green, 3, Place(273.4, 77.6, 4), Place(103.4, 370.8, 8.8)),
        map("west-africa", "WEST AFRICA", .octagon, .red, 3, Place(166.8, 135.5, 9), Place(123.2, 247.9, -5.8)),
        map("central-africa", "CENTRAL AFRICA", .ring, .violet, 3, Place(288.9, 174, -6.3), Place(260.2, 225.1, -13.3)),
        map("east-africa", "EAST AFRICA", .shield, .black, 3, Place(67.9, 91, 5.4), Place(256, 363.5, 7.4)),
        map("southern-africa", "SOUTHERN AFRICA", .plate, .blue, 3, Place(178.6, 233.3, -7.2), Place(257.2, 97.9, 8.3)),
        Stamp(id: "straight", title: "No wrong turns", task: "Finish any map in Orienteering without a single mistake.", ink: .red, page: 3, width: 96, height: 96,
              low: Place(60.3, 231.5, 4.8), tall: Place(81.2, 102.9, -5.4), marks: [
                // The marker that runners look for: a square cut from corner to corner, white above and solid below.
                .line("M3 3L93 3L93 93L3 93Z", 2.8), .solid("M87.5 8.5L87.5 87.5L8.5 87.5Z"),
                .words("NO", x: 21, y: 25, size: 15.5), .words("WRONG", x: 31, y: 41, size: 15.5),
                .words("TURNS", x: 64, y: 67, size: 15.5, out: true), .words("{date}", x: 60, y: 80.5, size: 9.4, out: true)]),

        map("north-america", "NORTH AMERICA", .plate, .violet, 4, Place(171.3, 77.1, -4), Place(260.6, 90.5, -4.9)),
        map("central-america", "CENTRAL AMERICA", .ring, .green, 4, Place(291.9, 84.1, 12.3), Place(266, 207.9, -10.8)),
        map("eastern-caribbean", "CARIBBEAN", .hexagon, .blue, 4, Place(157.2, 235.1, -4), Place(78.9, 208.1, 14.5)),
        map("south-america", "SOUTH AMERICA", .arch, .red, 4, Place(58.8, 92.3, -4), Place(273.3, 360.9, -4)),
        map("indian-ocean", "INDIAN OCEAN", .oval, .black, 4, Place(282.9, 241.6, -8.4), Place(94.4, 89.8, 7.2)),
        map("pacific", "PACIFIC", .diamond, .blue, 4, Place(227.8, 167.5, 14.7), Place(172.1, 285.4, 5)),
        Stamp(id: "world", title: "Round the world", task: "Finish all 23 maps in Orienteering.", ink: .violet, page: 4, width: 112, height: 112,
              low: Place(64.2, 206, -15.7), tall: Place(79.7, 360.3, 15.9), marks: [
                // A compass, with its points past the ring.
                .line(ring(56, 56, 43), 2.6), .line(ring(56, 56, 28.5), 1),
                .solid("M56 0.5L61 12.5L51 12.5Z"), .solid("M111.5 56L99.5 61L99.5 51Z"), .solid("M56 111.500L51 99.500L61 99.500Z"), .solid("M0.5 56L12.5 51L12.5 61Z"),
                .bent("ROUND THE WORLD", radius: 32.4, size: 11, top: true), .bent("ALL 23 MAPS", radius: 39.6, size: 10, top: false),
                .solid("M56 35L60.5 51.500L51.5 51.500Z"), .words("{date}", x: 56, y: 63, size: 8.6)]),

        Stamp(id: "first", title: "First flag", task: "Colour a flag from memory. No peeking.", ink: .green, page: 5, width: 80, height: 98,
              low: Place(168.1, 90.9, -8.2), tall: Place(85.4, 210.8, 4.5), marks: [
                .line("M7 1.5L73 1.5L78.5 7L78.5 91L73 96.5L7 96.5L1.5 91L1.5 7Z", 2.6),
                .line("M24 45L24 11", 2.6), .solid("M25 12C34 7 41 17 57 11.5L57 32C41 37.5 34 27.5 25 32.5Z"),
                .words("FIRST FLAG", x: 40, y: 62, size: 15.5), .line("M10 67L70 67", 0.9),
                .words("FROM MEMORY", x: 40, y: 77.5, size: 9.6), .words("{date}", x: 40, y: 89, size: 9)]),
        Stamp(id: "continents", title: "Six continents", task: "Colour a flag from every continent, all from memory.", ink: .blue, page: 5, width: 106, height: 106,
              low: Place(194.8, 228.9, 9.8), tall: Place(82.5, 353.5, -15.3), marks: [
                .line(ring(53, 53, 51.4), 2.6), .line(ring(53, 53, 34.5), 1.4),
                .bent("SIX CONTINENTS", radius: 38.6, size: 12.5, top: true), .bent("{date}", radius: 47, size: 10.5, top: false),
                .line(oval(53, 53, 13, 34.5) + "M53 18.5L53 87.5M18.5 53L87.5 53M24.5 34C40 42 66 42 81.5 34M24.5 72C40 64 66 64 81.5 72", 1.2)]),
        Stamp(id: "fifty", title: "Fifty flags", task: "Colour 50 flags from memory.", ink: .violet, page: 5, width: 98, height: 86,
              low: Place(296.4, 238.9, 10.1), tall: Place(283.3, 380.4, -5), marks: [
                .line(sides(6, 49, 43, 48, 0), 2.6), .line(sides(6, 49, 43, 43.6, 0), 0.9),
                .words("FROM MEMORY", x: 49, y: 20.5, size: 8), .words("50", x: 49, y: 54, size: 42), .words("FLAGS", x: 49, y: 66, size: 12), .words("{date}", x: 49, y: 76, size: 8.6)]),
        Stamp(id: "cards", title: "Known by sight", task: "Learn 25 flags by heart in Name That Flag: three right in a row for each.", ink: .black, page: 5, width: 104, height: 84,
              low: Place(64.1, 83.1, -5.9), tall: Place(131.1, 96.1, 6.7), marks: [
                .line("M88 70L102.5 70L102.5 1.5L18 1.5L18 13", 1.6), .line("M1.5 14.5L87 14.5L87 82.5L1.5 82.5Z", 2.6),
                .words("25", x: 44, y: 51, size: 36), .words("KNOWN BY SIGHT", x: 44, y: 63, size: 11), .words("{date}", x: 44, y: 75, size: 9)]),
        Stamp(id: "pairs", title: "Ten in a row", task: "Get ten pairs right in a row in False Flag.", ink: .red, page: 5, width: 112, height: 88,
              low: Place(97.1, 186.2, 14.7), tall: Place(263.3, 163.7, 9.6), marks: [
                .line(ring(38, 31, 29.6), 2.4), .line(ring(74, 31, 29.6), 2.4),
                .words("FALSE", x: 25, y: 34.5, size: 10.5), .words("10", x: 56, y: 38, size: 20), .words("FLAG", x: 87.5, y: 34.5, size: 10.5),
                .words("TEN IN A ROW", x: 56, y: 75, size: 15), .words("{date}", x: 56, y: 86, size: 9)]),
        Stamp(id: "maker", title: "Flag maker", task: "Invent a flag in New Nation and save it.", ink: .green, page: 5, width: 112, height: 80,
              low: Place(277.9, 131.1, -14.2), tall: Place(213.9, 286.2, -9.5), marks: [
                .line("M3 1L3 79", 3.6), .line("M8 6L110 6L95 36L110 66L8 66Z", 2.6),
                .words("NEW NATION", x: 50, y: 20, size: 10), .words("FLAG MAKER", x: 51.5, y: 41, size: 16.2), .words("{date}", x: 50, y: 56, size: 9.4)]),
    ]

    static func find(_ id: String) -> Stamp? { all.first { $0.id == id } }

    /// What to call stamps that have just been earned.
    static func heading(_ new: [String]) -> String { new.contains("prize") ? "Top prize" : new.count > 1 ? "\(new.count) new stamps" : "New stamp" }

    /// The emblem on the front of the passport, 120 by 120: a flag on its hoist, over the lines of a globe.
    static let crest: [Mark] = [
        .line(ring(60, 60, 57), 2.4), .line(ring(60, 60, 51.5), 0.9),
        .line("M12 78C34 68 86 68 108 78M23 95C42 86 78 86 97 95M60 71L60 111M46 71.500C38 84 36 97 39 107M74 71.500C82 84 84 97 81 107", 1.1),
        .line("M42 74L42 19", 3), .solid(ring(42, 16, 2.6)),
        .line("M44 23C55 17 65 29 90 22L82 36L90 50C65 57 55 45 44 51", 2.4), .solid("M44 25.500L61 37L44 48.500Z"),
    ]

    // MARK: Stamps for maps

    /// What the stamp of a map looks like. They all have its name, the best time and the day.
    private enum Look { case ring, oval, octagon, hexagon, diamond, plate, ticket, arch, shield }

    private static func map(_ id: String, _ name: String, _ look: Look, _ ink: Ink, _ page: Int, _ low: Place, _ tall: Place) -> Stamp {
        let title = Region.all.first { $0.id == id }!.name, w: Double, h: Double, marks: [Mark]
        switch look {
        case .ring:
            (w, h) = (100, 100)
            marks = [.line(ring(50, 50, 48.4), 2.6), .line(ring(50, 50, 33), 1), .bent(name, radius: 37, size: 12, top: true), .bent("ORIENTEERING", radius: 43.4, size: 8.4, top: false),
                     .words("{time}", x: 50, y: 56, size: 25), .words("{date}", x: 50, y: 67.5, size: 8.8)]
        case .oval:
            (w, h) = (120, 86)
            marks = [.line(oval(60, 43, 58.6, 41.6), 2.6), .line(oval(60, 43, 54, 37), 0.9), .words(name, x: 60, y: 26.5, size: 11), .line("M14 31.5L106 31.5M14 60L106 60", 0.9),
                     .words("{time}", x: 60, y: 55.5, size: 28), .words("{date}", x: 60, y: 71, size: 9.4)]
        case .octagon:
            (w, h) = (98, 98)
            marks = [.line(sides(8, 49, 49, 51, 22.5), 2.6), .line(sides(8, 49, 49, 46.5, 22.5), 0.9), .words(name, x: 49, y: 25, size: 12), .line("M7 32L91 32M7 66L91 66", 0.9),
                     .words("{time}", x: 49, y: 60, size: 31), .words("{date}", x: 49, y: 78, size: 9.4)]
        case .hexagon:
            (w, h) = (106, 92)
            marks = [.line(sides(6, 53, 46, 51.6, 0), 2.6), .line(sides(6, 53, 46, 46.8, 0), 0.9), .words(name, x: 53, y: 25, size: 12.5),
                     .words("{time}", x: 53, y: 55, size: 30), .words("{date}", x: 53, y: 69, size: 9.4)]
        case .diamond:
            (w, h) = (118, 118)
            marks = [.line("M59 2L116 59L59 116L2 59Z", 2.6), .line("M59 9L109 59L59 109L9 59Z", 0.9), .words(name, x: 59, y: 42, size: 12.5),
                     .words("{time}", x: 59, y: 70, size: 30), .words("{date}", x: 59, y: 83, size: 9.4)]
        case .plate:
            (w, h) = (116, 78)
            marks = [.line("M1.5 1.5L114.5 1.5L114.5 76.500L1.5 76.500Z", 2.8), .solid("M6 58L110 58L110 72L6 72Z"), .words(name, x: 58, y: 18.5, size: 13), .line("M10 23.500L106 23.5", 0.9),
                     .words("{time}", x: 58, y: 52, size: 31), .words("{date}", x: 58, y: 69, size: 10.5, out: true)]
        case .ticket:
            (w, h) = (118, 74)
            // A bite out of each side, as from a ticket.
            marks = [.line("M8 1.500L110 1.500C110 5.5 113 8.5 116.5 8.500L116.5 65.500C113 65.5 110 68.5 110 72.500L8 72.500C8 68.5 5 65.5 1.5 65.500L1.5 8.500C5 8.5 8 5.5 8 1.500Z", 2.6),
                     .words(name, x: 59, y: 19, size: 13.5), .line("M12 25L106 25M12 55L106 55", 0.9), .words("{time}", x: 59, y: 50.5, size: 28), .words("{date}", x: 59, y: 66.5, size: 9.6)]
        case .arch:
            (w, h) = (100, 104)
            marks = [.line("M1.5 102.500L1.5 50C1.5 23.2 23.2 1.5 50 1.500C76.8 1.5 98.5 23.2 98.5 50L98.5 102.500Z", 2.6),
                     .line("M17 80L17 50C17 31.8 31.8 17 50 17C68.2 17 83 31.8 83 50L83 80Z", 0.9), .bent(name, radius: 36.5, size: 12.5, top: true),
                     .words("{time}", x: 50, y: 67, size: 27), .words("{date}", x: 50, y: 95, size: 11)]
        case .shield:
            (w, h) = (96, 104)
            marks = [.line("M1.5 6C18 9 34 7 48 1.500C62 7 78 9 94.5 6L94.5 56C94.5 80 74 94 48 102.500C22 94 1.5 80 1.5 56Z", 2.6), .solid("M6.5 12C20 14 35 12.5 48 7.500C61 12.5 76 14 89.5 12L89.5 32L6.5 32Z"),
                     .words(name, x: 48, y: 27, size: 13, out: true), .words("{time}", x: 48, y: 63, size: 31), .words("{date}", x: 48, y: 77, size: 9.4)]
        }
        return Stamp(id: id, title: title, task: "Finish the \"\(title)\" map in Orienteering.", ink: ink, page: page, width: w, height: h, low: low, tall: tall, marks: marks)
    }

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

    /// A disc with a scalloped edge, like gathered ribbon.
    private static func frill(_ count: Int, _ x: Double, _ y: Double, _ r: Double, _ deep: Double) -> String {
        func at(_ i: Double, _ r: Double) -> String {
            let a = i / Double(count) * 2 * Double.pi
            return "\(n(x + r * cos(a))) \(n(y + r * sin(a)))"
        }
        var d = "M" + at(0, r - deep)
        for i in 0..<count {
            let i = Double(i), out = r + deep * 0.4
            d += "C\(at(i + 0.2, out)) \(at(i + 0.8, out)) \(at(i + 1, r - deep))"
        }
        return d + "Z"
    }

    private static func wave(from a: Double, to b: Double, y: Double, high: Double) -> String {
        let w = (b - a) / 2
        return "M\(n(a)) \(n(y))" + (0..<2).map { i in
            let x = a + Double(i) * w
            return "C\(n(x + w * 0.3)) \(n(y - high * 2)) \(n(x + w * 0.7)) \(n(y + high * 2)) \(n(x + w)) \(n(y))"
        }.joined()
    }
}
