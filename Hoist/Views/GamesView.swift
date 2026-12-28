import SwiftUI

/// What the Games tab leads to: the games, and the passport with a stamp for everything achieved in them.
/// On the page they are Flaggle, True Colours (`learn`), Name That Flag (`cards`), False Flag (`pairs`) and New Nation (`generator`).
enum Game: String, Hashable, Identifiable {
    case flaggle, learn, cards, pairs, generator, passport
    var id: Game { self }
    /// These two are played over the whole screen, without the tabs.
    var fillsScreen: Bool { self == .cards || self == .pairs }
}

/// The way in to the games. Each has a panel with its embroidered patch, and under them is a passport to fill. Flaggle comes first.
struct GamesView: View {
    @Binding var path: [Game]
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var header = Cloth.any()
    @State private var today = Atlas.shared.today()
    @State private var playing = ["activity", "tab"].compactMap { UserDefaults.standard.string(forKey: $0).flatMap(Game.init) }.first(where: \.fillsScreen)
    // The generator's flag is kept here, so that its name is on show and it is still there to go back to.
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
                        entry(game, width: row.count == 1 ? width : !wide ? (width - gap) / 2 : game == .flaggle ? 2 * third + gap : third, stacked: textSize.isAccessibilitySize || !single && game != .flaggle)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// `stacked` is with the patch over the words, and not beside them.
    private func entry(_ game: Game, width: CGFloat, stacked: Bool) -> some View {
        let (title, text, now) = words(game), lead = game == .flaggle
        let edge: CGFloat = width < 200 ? 14 : width < 360 && stacked ? 20 : lead && width > 440 ? 24 : 16
        let inside = width - 2 * edge, small = inside < 200
        let patch: CGFloat = lead && !stacked ? (width > 440 ? 180 : 122) : small ? 92 : 108
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))
        return Button { open(game) } label: {
            layout {
                if stacked { picture(game, patch) }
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
                if !stacked { picture(game, patch) }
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

    /// The patch of a game. The picture has room round it for its shadow, which the padding takes back, so that the edge of the patch lines up with the title.
    private func picture(_ game: Game, _ size: CGFloat) -> some View {
        Image(uiImage: Self.patches[game] ?? UIImage()).resizable().interpolation(.high)
            .frame(width: size, height: size)
            .padding(.horizontal, -0.053 * size)
            .padding(.top, -0.042 * size)
            .padding(.bottom, -0.064 * size)
    }

    /// From Tools/make_patches.swift.
    private static let patches = Dictionary(uniqueKeysWithValues: [Game.flaggle, .learn, .cards, .pairs, .generator].map { g in
        (g, Atlas.url("games/\(g.rawValue)", "png").flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage())
    })
}
