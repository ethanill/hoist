import SwiftUI

/// What the Games tab leads to: the games, and the passport with a stamp for everything achieved in them.
enum Game: String, Hashable { case learn, flaggle, generator, passport }

/// The way in to the games. Each is shown as what it is: a flag to colour, names to put on flags, a flag to make up, and a passport to fill.
struct GamesView: View {
    @Binding var path: [Game]
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var header = Cloth.any()
    @State private var today = Atlas.shared.today()
    @State private var four: [Country] = []
    // The generator's flag is kept here, so that it is on show and is still there to go back to.
    @State private var recipe = GeneratorView.first()
    @State private var locked: Set<Mixer.Slot> = []

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { room in
                let across = room.size.width >= 700 && room.size.width > room.size.height
                let top: CGFloat = room.size.height < 640 ? 100 : 124
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Text("Games")
                                .font(.bodoni(64, relativeTo: .largeTitle))
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .layoutPriority(1)
                                .accessibilityAddTraits(.isHeader)
                            HeaderFlag(cloth: $header)
                                .frame(minWidth: 110, maxWidth: 300)
                                .padding(.trailing, -20)
                        }
                        .frame(height: top)
                        let entries = ForEach([Game.learn, .flaggle, .generator], id: \.self) { entry($0, across: across, width: room.size.width) }
                        if across {
                            HStack(spacing: 18) { entries }
                        } else {
                            VStack(spacing: 14) { entries }
                        }
                        passport(width: room.size.width).padding(.top, 24)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
                    // The panels share out the screen, up to a point. Large text can still make them taller.
                    .frame(maxWidth: 1120, minHeight: min(room.size.height, top + 14 + (across ? 610 : 1000)))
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
                }
            }
            .onAppear {
                today = Atlas.shared.today()
                let never = LookAlike.twins.reduce(Set([today.code])) { $0.union($1) }
                four = Array(Atlas.shared.countries.filter { $0.name.count < 8 && !never.contains($0.code) && abs($0.aspect - 1.6) < 0.2 }.shuffled().prefix(4))
            }
        }
    }

    private func entry(_ game: Game, across: Bool, width: CGFloat) -> some View {
        let (title, text, now) = words(game)
        // Large text needs the whole width, so the picture goes on top.
        let stacked = across || textSize.isAccessibilitySize
        let wide = across ? (min(width, 1120) - 76) / 3 - 44 : stacked ? width - 72 : min((width - 86) * 0.5, 330)
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(spacing: 14))
        return Button { Passage.turn(keepsTabs: true) { path.append(game) } } label: {
            layout {
                if stacked { picture(game, wide: wide, high: across ? 180 : 150).frame(maxWidth: .infinity, maxHeight: across ? .infinity : nil) }
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.bodoni(34)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(text).font(.subheadline)
                    Text(now).font(.subheadline).foregroundStyle(Theme.haze).padding(.top, 3)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: across ? 136 : nil, alignment: .topLeading)
                if !stacked { picture(game, wide: wide, high: width > 600 ? 170 : 112).frame(width: wide) }
            }
            .padding(across ? 22 : 16)
            .frame(maxHeight: .infinity)
            .background(Theme.cloud, in: .rect(cornerRadius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(text) \(now)")
        .accessibilityAddTraits(.isButton)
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
        let box = room >= 900 ? CGSize(width: 86, height: 80) : room >= 660 ? CGSize(width: 74, height: 74) : CGSize(width: 88, height: 58)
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
                .overlay(alignment: .topTrailing) { if !wide, !large { PassportCrest().frame(width: 46, height: 46).padding(14) } }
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
                        if wide { HStack(spacing: room >= 900 ? 16 : 12) { stamps }.padding(.leading, 14) } else { VStack(spacing: 2) { stamps }.padding(.leading, 14) }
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
            return ("Learn", "Train your eye with colouring, flashcards and look-alikes.",
                    progress.painted.contains(today.code) ? "Today's flag is done: \(today.spokenName)" : "Today's flag: \(today.spokenName)")
        case .flaggle:
            let best = Difficulty.allCases.compactMap { d in progress.best(d).map { "\(d.name.lowercased()) \($0.total.clock)" } }
            return ("Flaggle", "Jumbled flags, a list of names and a ticking clock. Match them all.", best.isEmpty ? "Easy, medium or hard" : "Best: " + best.joined(separator: ", "))
        case .generator:
            return ("Generator", "Mash up real flags and invent your own country.", "Latest invention: \(Mixer.name(recipe))")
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
                        VectorCanvas(size: drawing.art.size) { sheet.draw(in: $0, paint: [:]) }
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
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
                ForEach(four) { c in
                    Color.clear.aspectRatio(3 / 2, contentMode: .fit)
                        .overlay(alignment: .bottomLeading) { FlagThumb(code: c.code) }
                        .overlay(alignment: .bottomTrailing) { if c == four.last { onItsWay(c.name) } }
                }
            }
            .frame(maxWidth: high * 1.9)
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
            .offset(x: 9, y: 11)
    }

    /// The same every day, so they say nothing about the colours of today's flag.
    private static let paints = ["#ce1126", "#fcd116", "#009b3a", "#0038a8", "#ffffff", "#000000"].map(RGB.init(hex:))
}
