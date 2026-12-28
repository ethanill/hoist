import SwiftUI

/// What the Games tab leads to: the games, and the passport with a stamp for everything achieved in them.
/// On the page they are Flaggle, True Colours (`learn`), Name That Flag (`cards`), False Flag (`pairs`) and New Nation (`generator`).
enum Game: String, Hashable, Identifiable {
    case flaggle, learn, cards, pairs, generator, passport
    var id: Game { self }
    /// These two are played over the whole screen, without the tabs.
    var fillsScreen: Bool { self == .cards || self == .pairs }
}

/// The way in to the games. Each is shown as what it is: names to put on flags, a flag to colour, a pack of cards, a pair that could be twins,
/// a flag to make up, and a passport to fill. Flaggle comes first.
struct GamesView: View {
    @Binding var path: [Game]
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var header = Cloth.any()
    @State private var today = Atlas.shared.today()
    /// Flags to match, cards to turn, and a pair with the one that is being asked for.
    @State private var six: [Country] = []
    @State private var pack: [Country] = []
    @State private var twins: (pair: LookAlike, asked: String)?
    @State private var playing = ["activity", "tab"].compactMap { UserDefaults.standard.string(forKey: $0).flatMap(Game.init) }.first(where: \.fillsScreen)
    // The generator's flag is kept here, so that it is on show and is still there to go back to.
    @State private var recipe = GeneratorView.first()
    @State private var locked: Set<Mixer.Slot> = []

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { room in
                let top: CGFloat = room.size.height < 640 ? 100 : 124
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // The flag hangs a little way in from its own edge, so the gap looks twice as wide as this.
                        HStack(spacing: 12) {
                            Text("Games")
                                .font(.bodoni(room.size.width < 500 ? 58 : 64, relativeTo: .largeTitle))
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .layoutPriority(1)
                                .accessibilityAddTraits(.isHeader)
                            HeaderFlag(cloth: $header)
                                .frame(minWidth: 110, maxWidth: 300)
                                .padding(.trailing, -20)
                        }
                        .frame(height: top)
                        .padding(.bottom, 8)
                        panels(width: min(room.size.width, 1120) - 40)
                        passport(width: room.size.width).padding(.top, 24)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .paperPage()
            .withoutBar()
            .navigationTitle("Games")
            .navigationDestination(for: Game.self) { game in
                switch game {
                case .learn: LearnView()
                case .flaggle: FlaggleHome(browse: browse)
                case .generator: GeneratorView(recipe: $recipe, locked: $locked)
                case .passport: PassportView { path.removeAll { $0 == .passport } }
                case .cards, .pairs: EmptyView()
                }
            }
            .fullScreenCover(item: $playing) { game in
                Group { if game == .cards { Flashcards() } else { LookAlikeQuiz() } }.tellsOfStamps()
            }
            .onAppear {
                today = Atlas.shared.today()
                let never = LookAlike.twins.reduce(Set([today.code])) { $0.union($1) }
                six = Array(Atlas.shared.countries.filter { $0.name.count < 8 && !never.contains($0.code) && abs($0.aspect - 1.6) < 0.2 }.shuffled().prefix(6))
                pack = Array(Atlas.shared.countries.filter { $0 != today && abs($0.aspect - 1.5) < 0.12 }.shuffled().prefix(3))
                func fits(_ code: String) -> Bool { code != today.code && Atlas.shared[code].name.count < 12 && Atlas.shared[code].aspect > 1.4 }
                twins = LookAlike.all.filter { fits($0.a) && fits($0.b) }.randomElement().map { ($0, Bool.random() ? $0.a : $0.b) }
            }
        }
    }

    /// Flaggle across the top and the others in pairs. With more room, True Colours is beside it and the other three are below.
    private func panels(width: CGFloat) -> some View {
        let wide = width >= 700, gap: CGFloat = width >= 480 ? 18 : 12
        // Large text needs the whole width.
        let single = textSize >= .xxLarge && !wide || textSize.isAccessibilitySize
        let rows: [[Game]] = single ? [[.flaggle], [.learn], [.cards], [.pairs], [.generator]] : wide ? [[.flaggle, .learn], [.cards, .pairs, .generator]] : [[.flaggle], [.learn, .cards], [.pairs, .generator]]
        let third = (width - 2 * gap) / 3
        return VStack(spacing: gap) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(row) { game in
                        entry(game, width: row.count == 1 ? width : !wide ? (width - gap) / 2 : game == .flaggle ? 2 * third + gap : third, stacked: single || game != .flaggle)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// `stacked` is with the picture over the words, and not beside them.
    private func entry(_ game: Game, width: CGFloat, stacked: Bool) -> some View {
        let (title, text, now) = words(game), lead = game == .flaggle
        let edge: CGFloat = width < 200 ? 14 : width < 360 && stacked ? 20 : lead && width > 440 ? 24 : 16
        let inside = width - 2 * edge, small = inside < 200
        let high: CGFloat = small ? 76 : 112
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: small ? 10 : 14)) : AnyLayout(HStackLayout(spacing: width > 440 ? 26 : 18))
        return Button { open(game) } label: {
            layout {
                if stacked { picture(game, wide: min(inside, 330), high: high).frame(maxWidth: .infinity).frame(height: lead ? nil : high * 1.36) }
                VStack(alignment: .leading, spacing: 5) {
                    // The four smaller names are all set at one size, that of the longest one that fits.
                    Text(title).font(.bodoni(lead ? (width > 440 ? 50 : 42) : min(32, inside * 0.155))).lineLimit(1).minimumScaleFactor(0.6)
                    Text(text).fixedSize(horizontal: false, vertical: true)
                    if stacked { Spacer(minLength: 0) }
                    Text(now).foregroundStyle(Theme.haze).padding(.top, 3).fixedSize(horizontal: false, vertical: true)
                }
                .font(small ? .footnote : lead && width > 440 ? .body : .subheadline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                if !stacked { picture(game, wide: inside * (width > 440 ? 0.54 : 0.43), high: high).frame(width: inside * (width > 440 ? 0.54 : 0.43)) }
            }
            .padding(.horizontal, edge)
            .padding(.vertical, small ? 14 : 18)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(Theme.cloud, in: .rect(cornerRadius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(text) \(now)")
        .accessibilityAddTraits(.isButton)
    }

    private func open(_ game: Game) {
        if game.fillsScreen { Passage.turn { playing = game } } else { Passage.turn(keepsTabs: true) { path.append(game) } }
    }

    /// The way in to the passport. It is the passport itself, so as not to be taken for another game: the cover, and past its
    /// edge a page with the top prize once it is won, the latest stamps, and outlines of those to come.
    private func passport(width: CGFloat) -> some View {
        let got = progress.stamps, new = progress.freshStamps.count, room = min(width, 1120) - 40, large = textSize.isAccessibilitySize
        let title = "Passport", text = "Earn stamps for fast times, clean rounds and flags you know by heart."
        let now = "\(got.count) of \(Stamp.all.count) stamps" + (new > 0 ? ", \(new) new" : "")
        func when(_ s: Stamp) -> String { s.id == "prize" ? "9" : got[s.id]! }
        let latest = Stamp.all.filter { got[$0.id] != nil }.enumerated().sorted { (when($1.element), $0.offset) < (when($0.element), $1.offset) }.map(\.element)
        let shown = (latest + Stamp.all.filter { got[$0.id] == nil }).prefix(room >= 900 ? 4 : room >= 660 ? 3 : 2)
        // Each stamp fits a box, as some are much wider than others.
        let box = room >= 900 ? CGSize(width: 86, height: 80) : room >= 660 ? CGSize(width: 74, height: 74) : CGSize(width: 84, height: 50)
        let wide = room >= 660, shape = UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 16, topTrailingRadius: 16)
        // It opens by itself, so nothing is painted on the way.
        return Button { path.append(.passport) } label: {
            HStack(spacing: 0) {
                HStack(spacing: 20) {
                    if wide, !large { PassportCrest().frame(width: 88, height: 88) }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title).font(.bodoni(34)).lineLimit(1).minimumScaleFactor(0.7).padding(.trailing, wide || large ? 0 : 52) // clear of the emblem
                        Text(text).font(.subheadline)
                        Text(now).font(.subheadline).opacity(0.78).padding(.top, 3)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Theme.gilt)
                .padding(.vertical, 14)
                .padding(.leading, wide ? 34 : 28)
                .padding(.trailing, wide ? 24 : 14)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .topTrailing) { if !wide, !large { PassportCrest().frame(width: 40, height: 40).padding(.top, 12).padding(.trailing, 14) } }
                .background {
                    shape.fill(Theme.cover)
                        .overlay(alignment: .leading) {
                            // The crease next to the spine.
                            LinearGradient(colors: [.clear, .black.opacity(0.32), .white.opacity(0.1), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 8).padding(.leading, 11)
                        }
                        .shadow(color: .black.opacity(large ? 0 : 0.34), radius: 5, x: 3)
                }
                .frame(width: large ? nil : room * (room >= 900 ? 0.59 : wide ? 0.58 : 0.66))
                .zIndex(1)
                if !large {
                    Group {
                        let stamps = ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                            StampPicture(stamp: s)
                                .frame(width: min(box.width, box.height * s.width / s.height))
                                .opacity(got[s.id] == nil ? 0.62 : 1)
                                .rotationEffect(.degrees([-7, 6, -3, 6][i]))
                        }
                        if wide { HStack(spacing: room >= 900 ? 16 : 12) { stamps }.padding(.leading, 14) } else { VStack(spacing: 8) { stamps }.padding(.leading, 14) }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    .background { PagePrint().frame(width: 560, height: 200).opacity(0.55) }
                    .background(Theme.leaf)
                    .clipShape(.rect(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 12, topTrailingRadius: 12))
                    .padding([.vertical, .trailing], 5)
                    .padding(.leading, -14)
                }
            }
            .frame(minHeight: 132)
            .fixedSize(horizontal: false, vertical: true)
            .background { shape.fill(Theme.cover).shadow(color: .black.opacity(0.24), radius: 5, y: 2) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(text) \(now)")
        .accessibilityAddTraits(.isButton)
    }

    private func words(_ game: Game) -> (title: String, text: String, now: String) {
        switch game {
        case .learn:
            return ("True Colours", "Colour a flag from memory. There's a new one every day.",
                    progress.painted.contains(today.code) ? "Today's flag is done: \(today.spokenName)" : "Today's flag: \(today.spokenName)")
        case .flaggle:
            let best = Difficulty.allCases.compactMap { d in progress.best(d).map { "\(d.name.lowercased()) \($0.total.clock)" } }
            return ("Flaggle", "Jumbled flags, a list of names and a ticking clock. Match them all.", best.isEmpty ? "Easy, medium or hard" : "Best: " + best.joined(separator: ", "))
        case .generator:
            return ("New Nation", "Mash up real flags and invent your own country.", "Latest: \(Mixer.name(recipe))")
        case .cards:
            return ("Name That Flag", "One flag at a time. Say whose it is, then turn the card.", "\(progress.knownCount) of \(Atlas.shared.countries.count) known")
        case .pairs:
            return ("False Flag", "Two flags that could be twins. Don't pick the impostor.", "\(LookAlike.all.count) pairs")
        case .passport:
            return ("", "", "")
        }
    }

    /// The largest flag of these proportions that fits.
    private func fitted(_ size: CGSize, _ wide: CGFloat, _ high: CGFloat) -> CGSize {
        let w = min(wide, high * size.width / size.height)
        return CGSize(width: w, height: w * size.height / size.width)
    }

    @ViewBuilder private func picture(_ game: Game, wide: CGFloat, high: CGFloat) -> some View {
        let small = high * 0.17
        switch game {
        case .learn:
            let drawing = Atlas.shared.drawing(today.code), size = fitted(drawing.art.size, wide, high)
            VStack(spacing: 11) {
                Group {
                    if progress.painted.contains(today.code) {
                        FlagCanvas(drawing: drawing)
                    } else {
                        let sheet = PaintSheet(drawing)
                        // A canvas leaves out lines thinner than half a dot of the screen, which these would be on an iPad.
                        VectorCanvas(size: drawing.art.size) { sheet.draw(in: $0, paint: [:], line: max(3, 0.6 * drawing.art.size.width / size.width)) }
                            .shadow(color: .black.opacity(0.28), radius: 1)
                    }
                }
                .frame(width: size.width, height: size.height)
                HStack(spacing: small * 0.36) {
                    ForEach(Self.paints, id: \.self) { p in
                        Circle().fill(Color(p)).frame(width: small * 0.92, height: small * 0.92).shadow(color: .black.opacity(0.4), radius: 0.6)
                    }
                }
            }
        case .flaggle:
            // A narrow page has room for four of the six.
            let shown = wide > 240 ? six : Array(six.suffix(4)), across = wide > 240 ? 3 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: across), spacing: 9) {
                ForEach(shown) { c in
                    Color.clear.aspectRatio(3 / 2, contentMode: .fit)
                        .overlay(alignment: .bottomLeading) { FlagThumb(code: c.code) }
                        .overlay(alignment: .bottomTrailing) { if c == six.last { onItsWay(c.name).offset(x: across == 3 ? 9 : 4, y: 11) } }
                }
            }
            .frame(maxWidth: high * (across == 3 ? 3.7 : 2.4))
        case .generator:
            let size = fitted(Mixer.size(recipe), wide, high)
            VStack(spacing: 11) {
                MixedFlag(recipe: recipe).frame(width: size.width, height: size.height)
                HStack(spacing: small * 0.36) {
                    FlagThumb(code: recipe.layout)
                    HStack(spacing: 0) { ForEach(Atlas.shared.kit[recipe.colours]!.palette, id: \.self) { Color($0) } }
                        .frame(width: small * 1.5)
                        .shadow(color: .black.opacity(0.28), radius: 0.6)
                    if let e = recipe.emblem { EmblemCrop(code: e).frame(width: small) }
                }
                .frame(height: small)
            }
        case .cards:
            // Dealt a little untidily.
            ZStack {
                ForEach(Array(pack.enumerated()), id: \.element.id) { i, c in
                    FlagThumb(code: c.code)
                        .padding(high * 0.08)
                        .frame(width: high * 1.32, height: high)
                        .background { RoundedRectangle(cornerRadius: high * 0.09).fill(Theme.card).shadow(color: .black.opacity(0.32), radius: 2, y: 1) }
                        .rotationEffect(.degrees([11, -10, 1.5][i]))
                        .offset(x: high * [0.106, -0.106, 0][i], y: high * [0.03, 0.02, 0][i])
                }
            }
        case .pairs:
            if let twins {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach([twins.pair.a, twins.pair.b], id: \.self) { FlagThumb(code: $0) }
                }
                .frame(maxWidth: min(wide, high * 2.7), maxHeight: high * 0.95)
                .overlay(alignment: .bottom) { slip("\(Atlas.shared[twins.asked].name)?").offset(y: 13) }
                .padding(.bottom, 13)
            }
        case .passport:
            EmptyView()
        }
    }

    /// A name being dragged to its flag, as it looks in the game.
    private func onItsWay(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.ink, in: .rect(cornerRadius: 8))
            .shadow(color: .black.opacity(0.32), radius: 7, y: 5)
            .fixedSize()
            .rotationEffect(.degrees(-6))
    }

    /// A slip of card with a name on it.
    private func slip(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background { RoundedRectangle(cornerRadius: 3).fill(Theme.card).shadow(color: .black.opacity(0.34), radius: 2, y: 1) }
            .fixedSize()
            .rotationEffect(.degrees(-2))
    }

    /// The same every day, so they say nothing about the colours of today's flag.
    private static let paints = ["#ce1126", "#fcd116", "#009b3a", "#0038a8", "#ffffff", "#000000"].map(RGB.init(hex:))
}
