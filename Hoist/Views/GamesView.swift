import SwiftUI

/// What the Games tab leads to: the games, and the passport with a stamp for everything achieved in them.
/// On the page they are Flaggle, Orienteering, False Flag (`pairs`), True Colours (`learn`), Name That Flag (`cards`), New Nation
/// (`generator`) and The Gauntlet.
enum Game: String, Hashable, Identifiable {
    case flaggle, orienteering, learn, cards, pairs, generator, gauntlet, passport
    var id: Game { self }
    /// These two are played over the whole screen, without the tabs.
    var fillsScreen: Bool { self == .cards || self == .pairs }
}

/// The way in to the games. Each has a panel with its embroidered patch, and under them is a passport to fill. Flaggle, Orienteering and
/// False Flag lead, as equals.
/// The Gauntlet is made of all three and comes last, as it opens only to those who have come far enough in the first two.
struct GamesView: View {
    @Binding var path: [Game]
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var header = Cloth.any()
    @State private var today = Atlas.shared.today()
    @State private var playing = ["activity", "tab"].compactMap { UserDefaults.standard.string(forKey: $0).flatMap(Game.init) }.first(
        where: \.fillsScreen)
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
                        // It opens by itself, so nothing is painted on the way.
                        PassportPanel(words: words(.passport), room: min(room.size.width, 1120) - 40) { path.append(.passport) }
                            .padding(.top, 24)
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
                Group {
                    switch game {
                    case .learn: LearnView()
                    case .flaggle: FlaggleHome(browse: browse)
                    case .orienteering: OrienteeringHome(browse: browse)
                    case .generator: GeneratorView(recipe: $recipe, locked: $locked)
                    case .gauntlet: GauntletHome(browse: browse)
                    case .passport: PassportView()
                    case .cards, .pairs: EmptyView()
                    }
                }
                .paintsTheWayBack(keepsTabs: game != .gauntlet) { path.removeAll { $0 == game } }
            }
            .fullScreenCover(item: $playing) { game in
                if game == .cards {
                    Flashcards().tellsOfStamps()
                } else {
                    FalseFlagGame {
                        playing = nil
                        browse()
                    }
                }
            }
            .onAppear {
                today = Atlas.shared.today()
                if progress.gauntletLocked != nil { path.removeAll { $0 == .gauntlet } }  // opened there from outside
            }
        }
    }

    private static let leads: [Game] = [.flaggle, .orienteering, .pairs], others: [Game] = [.learn, .cards, .generator]

    /// Flaggle, Orienteering and False Flag across the top, alike in every size, and the others in smaller panels below. With more room, those
    /// three are side by side, and so are the others.
    /// The Gauntlet is at the end, the whole way across.
    private func panels(width: CGFloat) -> some View {
        let gap: CGFloat = width >= 480 ? 16 : 12, large = textSize.isAccessibilitySize
        let wide = width >= 660 && !large
        func line(_ row: [Game], stacked: Bool) -> some View {
            HStack(spacing: gap) {
                ForEach(row) { entry($0, width: (width - gap * CGFloat(row.count - 1)) / CGFloat(row.count), stacked: stacked, wide: wide) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        return VStack(spacing: gap) {
            if wide {
                line(Self.leads, stacked: true)
                line(Self.others, stacked: width < 900)
            } else {
                AsHighAsEachOther(gap: gap) { ForEach(Self.leads) { entry($0, width: width, stacked: large) } }
                ForEach(Self.others) { entry($0, width: width, stacked: large) }
            }
            line([.gauntlet], stacked: large)
        }
    }

    /// `stacked` is with the patch over the words, and not beside them. `wide` is on a page with several side by side.
    private func entry(_ game: Game, width: CGFloat, stacked: Bool, wide: Bool = false) -> some View {
        let (title, text, now) = words(game), lead = !Self.others.contains(game), shut = game == .gauntlet && progress.gauntletLocked != nil
        let edge: CGFloat = lead && width > 440 ? 24 : wide ? 20 : 16, inside = width - 2 * edge
        let patch: CGFloat = lead ? (width > 440 ? 156 : stacked ? min(156, inside * 0.62) : 112) : stacked ? 104 : 84
        // "Orienteering" is the longest name of the three at the top, so the size of them all is what lets it fit.
        let name: CGFloat = lead ? min(width > 440 ? 48 : stacked ? 46 : 42, (stacked ? inside : inside - 18 - patch * 0.894) / 5) : 26
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))
        let panel = layout {
            if stacked { picture(game, patch) }
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.bodoni(name)).lineLimit(1).minimumScaleFactor(0.6)
                // The last two words stay together, so that neither is left alone on a line.
                Text(text.replacing(#/ (\S+)$/#) { "\u{a0}\($0.1)" }).fixedSize(horizontal: false, vertical: true)
                if stacked { Spacer(minLength: 0) }
                Text(now).foregroundStyle(shut ? Theme.ink : Theme.haze).padding(.top, 3).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(shut ? Theme.haze : Theme.ink)
            .font(lead && (width > 440 || stacked && width > 260) ? .body : .subheadline)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            if !stacked { picture(game, patch) }
        }
        .padding(.horizontal, edge)
        .padding(.vertical, lead ? 18 : 14)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        // Still shut, it is only an outline, like a stamp that has not been earned.
        .background {
            if shut {
                RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line)
            } else {
                RoundedRectangle(cornerRadius: 14).fill(Theme.cloud)
            }
        }
        .contentShape(.rect)
        // And it is a sign, not a button.
        return Group {
            if shut {
                panel
            } else {
                Button {
                    open(game)
                } label: {
                    panel
                }.buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(title). \(text) \(now)" + (badge(game) == "cleared" ? ". Cleared" : badge(game) == "flawless" ? ". Flawless run" : "")
        )
        .accessibilityAddTraits(shut ? .isStaticText : .isButton)
    }

    private func open(_ game: Game) {
        if game.fillsScreen { return Passage.turn { playing = game } }
        // The Gauntlet darkens the tab bar as well.
        Passage.turn(keepsTabs: game != .gauntlet) { path.append(game) }
    }

    /// What a panel says: its name, what it is, and how far the reader has got.
    typealias Words = (title: String, text: String, now: String)

    private func words(_ game: Game) -> Words {
        switch game {
        case .learn:
            return (
                "True Colours", "Colour a flag from memory. There's a new one every day.",
                progress.painted.contains(today.code) ? "Today's flag is done: \(today.spokenName)" : "Today's flag: \(today.spokenName)"
            )
        case .flaggle:
            let best = Difficulty.allCases.compactMap { d in progress.best(d).map { "\(d.name.lowercased()) \($0.total.clock)" } }
            return (
                "Flaggle", "Jumbled flags and a ticking clock. Match them all.",
                best.isEmpty ? "Easy, medium or hard" : "Best: " + best.joined(separator: ", ")
            )
        case .orienteering:
            let done = Region.all.count { progress.best($0) != nil }
            return (
                "Orienteering", "Ten flags, one map. Plant each flag where it belongs.",
                done == 0 ? "\(Region.all.count) maps to explore" : "\(done) of \(Region.all.count) maps finished"
            )
        case .generator:
            return ("New Nation", "Mash up real flags and invent your own country.", "Latest: \(Mixer.name(recipe))")
        case .cards:
            return (
                "Name That Flag", "One flag at a time. Say whose it is, then turn the card.",
                "\(progress.knownCount) of \(Atlas.shared.countries.count) known"
            )
        case .pairs:
            return (
                "False Flag", "Near twins against the clock. Don't pick the impostor.",
                progress.pairs.map { "Best: \($0.total.clock)" } ?? "\(LookAlike.all.count) pairs, \(PairRound.limit) chances"
            )
        case .gauntlet:
            return (
                "The Gauntlet", "Ten chances, no mercy and something that bites.",
                progress.gauntletLocked ?? progress.gauntlet.map { "Best: \($0.total.clock)" } ?? "It's open. Good luck."
            )
        case .passport:
            let new = progress.freshStamps.count
            return (
                "Passport", "Earn stamps for maps you finish, fast times and flags you know by heart.",
                "\(progress.stamps.count) of \(Stamp.all.count) stamps" + (new > 0 ? ", \(new) new" : "")
            )
        }
    }

    /// The patch of a game. The picture has room round it for its shadow, which the padding takes back, so that the edge of the patch
    /// lines up with the title.
    private func picture(_ game: Game, _ size: CGFloat) -> some View {
        Patch(name: game.rawValue, over: badge(game), size: size)
    }

    /// What is sewn over it.
    private func badge(_ game: Game) -> String? {
        game == .gauntlet ? progress.gauntletBadge : game == .pairs && progress.flawlessPairs ? "flawless" : nil
    }
}

/// The way in to the passport. It is the passport itself, so as not to be taken for another game: the cover, and past its
/// edge a page with the top prize once it is won, the latest stamps, and outlines of those to come.
private struct PassportPanel: View {
    let words: GamesView.Words
    /// How wide the panel is.
    let room: CGFloat
    let open: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize

    /// Very large text has the whole width, and the page of stamps gives way to it.
    private var large: Bool { textSize.isAccessibilitySize }
    private var wide: Bool { room >= 660 }
    private var widest: Bool { room >= 900 }
    private let shape = UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5, bottomTrailingRadius: 16, topTrailingRadius: 16)

    var body: some View {
        Button(action: open) {
            HStack(spacing: 0) {
                cover.frame(width: large ? nil : room * (widest ? 0.59 : wide ? 0.58 : 0.66)).zIndex(1)
                if !large { page }
            }
            .frame(minHeight: 132)
            .fixedSize(horizontal: false, vertical: true)
            .background { shape.fill(Theme.cover).shadow(color: .black.opacity(0.24), radius: 5, y: 2) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(words.title). \(words.text) \(words.now)")
        .accessibilityAddTraits(.isButton)
    }

    private var cover: some View {
        HStack(spacing: 20) {
            if wide, !large { PassportCrest().frame(width: 88, height: 88) }
            VStack(alignment: .leading, spacing: 5) {
                Text(words.title).font(.bodoni(34)).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.trailing, wide || large ? 0 : 52)  // clear of the emblem
                Text(words.text).font(.subheadline)
                Text(words.now).font(.subheadline).opacity(0.78).padding(.top, 3)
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
        .overlay(alignment: .topTrailing) {
            if !wide, !large { PassportCrest().frame(width: 40, height: 40).padding(.top, 12).padding(.trailing, 14) }
        }
        .background {
            shape.fill(Theme.cover)
                .overlay(alignment: .leading) {
                    // The crease next to the spine.
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.32), .white.opacity(0.1), .clear], startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: 8)
                    .padding(.leading, 11)
                }
                .shadow(color: .black.opacity(large ? 0 : 0.34), radius: 5, x: 3)
        }
    }

    private var page: some View {
        // Each stamp fits a box, as some are much wider than others.
        let box = widest ? CGSize(width: 86, height: 80) : wide ? CGSize(width: 74, height: 74) : CGSize(width: 84, height: 50)
        let layout = wide ? AnyLayout(HStackLayout(spacing: widest ? 16 : 12)) : AnyLayout(VStackLayout(spacing: 8))
        return layout {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                StampPicture(stamp: s)
                    .frame(width: min(box.width, box.height * s.width / s.height))
                    .opacity(progress.stamps[s.id] == nil ? 0.62 : 1)
                    .rotationEffect(.degrees([-7, 6, -3, 6][i]))
            }
        }
        .padding(.leading, 14)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .background { PagePrint().frame(width: 560, height: 200).opacity(0.55) }
        .background(Theme.leaf)
        .clipShape(.rect(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 12, topTrailingRadius: 12))
        .padding([.vertical, .trailing], 5)
        .padding(.leading, -14)
    }

    private var shown: [Stamp] {
        let got = progress.stamps
        func when(_ s: Stamp) -> String { s.id == Stamp.prize ? "9" : got[s.id]! }
        let latest = Stamp.all.filter { got[$0.id] != nil }.enumerated().sorted {
            (when($1.element), $0.offset) < (when($0.element), $1.offset)
        }.map(\.element)
        return Array((latest + Stamp.all.filter { got[$0.id] == nil }).prefix(widest ? 4 : wide ? 3 : 2))
    }
}

/// An embroidered patch, from Tools/make_patches.swift. Something else can be sewn over it, which has the room of a whole patch round it.
struct Patch: View {
    let name: String
    var over: String?
    let size: CGFloat

    var body: some View {
        ZStack {
            Image(uiImage: Self.picture("games/\(name)")).resizable().interpolation(.high)
            if let over {
                // The ribbon of a flawless run is the one that goes on a level.
                Image(uiImage: over == "flawless" ? Self.ribbon : Self.picture("games/\(over)")).resizable().interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        .padding(.horizontal, -0.053 * size)
        .padding(.top, -0.042 * size)
        .padding(.bottom, -0.064 * size)
        .accessibilityHidden(true)
    }

    @MainActor private static var read: [String: UIImage] = [:]
    /// Read once, when it is first needed, and kept.
    @MainActor static func picture(_ path: String) -> UIImage {
        if let hit = read[path] { return hit }
        let new = UIImage.bundled(path)
        read[path] = new
        return new
    }
    /// What goes over a level or a map that has been finished without a mistake.
    @MainActor static var ribbon: UIImage { picture("levels/flawless") }
}

/// One view above another, all of them as high as the highest.
private struct AsHighAsEachOther: Layout {
    let gap: CGFloat

    private func high(_ views: Subviews, _ width: CGFloat?) -> CGFloat {
        views.map { $0.sizeThatFits(.init(width: width, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let wide = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)).width }.max() ?? 0
        return CGSize(
            width: wide, height: high(subviews, proposal.width) * CGFloat(subviews.count) + gap * CGFloat(max(0, subviews.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let h = high(subviews, proposal.width)
        for (i, v) in subviews.enumerated() {
            v.place(at: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(i) * (h + gap)), proposal: .init(width: bounds.width, height: h))
        }
    }
}
