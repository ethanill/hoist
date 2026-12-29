import SwiftUI

struct IndexView: View {
    @Binding var path: [FlagStep]

    @Environment(Progress.self) private var progress
    @State private var query = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var continent: String?
    @State private var hand = GlobeHand()

    static let continents = ["Africa", "Asia", "Europe", "North America", "South America", "Oceania"]

    private var sought: String { query.trimmingCharacters(in: .whitespaces) }

    /// What the search found, or every flag when there is no search.
    private var results: FlagSearch.Results {
        var r = sought.isEmpty ? FlagSearch.Results(named: Atlas.shared.countries) : FlagSearch.shared.find(sought)
        if let continent {
            r.named.removeAll { $0.continent != continent }
            r.showing.removeAll { $0.country.continent != continent }
        }
        return r
    }

    private func open(_ c: Country) {
        Passage.turn(.pageOwn, keepsTabs: true) { path = [.flag(c)] }
    }

    private var orb: some View {
        Button {
            Flight.out(hand) { path = [.globe] }
        } label: {
            GlobeOrb().frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Globe of flags")
    }

    var body: some View {
        let results = results
        let sections = Dictionary(grouping: results.named, by: \.letter).sorted { $0.key < $1.key }.map {
            (letter: $0.key, flags: $0.value)
        }
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        ForEach(sections, id: \.letter) { section in
                            LetterSection(letter: section.letter, flags: section.flags, painted: progress.painted, open: open)
                                .id(section.letter)
                        }
                        if !results.showing.isEmpty {
                            FoundSection(
                                hits: results.showing, sought: sought, insteadOf: results.insteadOf, painted: progress.painted, open: open)
                        }
                    }
                    .id("results")
                    .padding(.leading, 14)
                    .padding(.trailing, 32)
                    .padding(.bottom, 8)
                }
                .safeAreaPadding(.top, 8)
                .scrollIndicators(.hidden)
                .overlay(alignment: .trailing) {
                    if sought.isEmpty {
                        LetterScrubber(letters: sections.map(\.letter)) { proxy.scrollTo($0, anchor: .top) }
                    }
                }
                .onChange(of: sought) { proxy.scrollTo("results", anchor: .top) }
                .overlay {
                    if results.isEmpty {
                        ContentUnavailableView(
                            "No flag matches “\(sought)”", systemImage: "flag.slash",
                            description: Text(
                                continent.map { "You are only searching \($0). Choose All continents to widen the search." }
                                    ?? "Try a country, a capital, or something on a flag, such as bird, green star or cross."))
                    }
                }
            }
            .paperPage()
            .navigationTitle(continent ?? "Flag Index")
            .navigationBarTitleDisplayMode(.inline)
            // Always shown: if it collapsed, the A to Z strip would move under the finger.
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Country, capital or symbol")
            .toolbar {
                ToolbarItem(placement: .principal) { PageTitle(continent ?? "Flag Index") }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Continent", selection: $continent) {
                            Text("All continents").tag(String?.none)
                            ForEach(Self.continents, id: \.self) { Text($0).tag(Optional($0)) }
                        }
                    } label: {
                        Label(
                            "Continent",
                            systemImage: continent == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                }
                // The globe is a picture, and needs no button drawn round it.
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarTrailing) { orb }.sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarTrailing) { orb }
                }
            }
            .task { await Globe.shared.readAhead() }
            .navigationDestination(for: FlagStep.self) { step in
                switch step {
                case .globe: GlobeView(hand: hand, open: open) { Flight.home(hand) { path.removeAll() } }
                default: FlagStepPage(step: step, path: $path) { hand in Flight.home(hand) { path.removeAll() } }
                }
            }
        }
    }
}

private struct LetterSection: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let letter: String
    let flags: [Country]
    let painted: Set<String>
    let open: (Country) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // M is the widest there is, and it has to stay clear of its flags.
            Text(letter)
                .font(.bodoni(40, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .foregroundStyle(Theme.ink)
                .frame(width: 30, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: IndexCell.columns(textSize), alignment: .leading, spacing: 16) {
                ForEach(flags) { c in
                    Button {
                        open(c)
                    } label: {
                        IndexCell(country: c, painted: painted.contains(c.code))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Flags that show what was searched for, each with the thing that matched.
private struct FoundSection: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let hits: [FlagSearch.Hit]
    let sought: String
    let insteadOf: String?
    let painted: Set<String>
    let open: (Country) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(hits.count) \(hits.count == 1 ? "flag" : "flags") with “\(insteadOf ?? sought)”")
                    .font(.bodoni(28, relativeTo: .title2))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if insteadOf != nil {
                    Text("Nothing matches “\(sought)” exactly.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.haze)
                }
            }
            LazyVGrid(columns: IndexCell.columns(textSize), alignment: .leading, spacing: 18) {
                ForEach(hits) { h in
                    Button {
                        open(h.country)
                    } label: {
                        IndexCell(country: h.country, painted: painted.contains(h.country.code), why: h.why)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, -14)  // there is no A to Z strip beside a search
    }
}

private struct IndexCell: View {
    /// Fewer flags go across when the text is very large, so that there is room for their names.
    static func columns(_ size: DynamicTypeSize) -> [GridItem] {
        [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 140 : 88, maximum: 170), spacing: 14, alignment: .top)]
    }

    @Environment(\.dynamicTypeSize) private var textSize
    let country: Country
    let painted: Bool
    var why: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Every flag hangs from the same line whatever its proportions.
            Color.clear
                .aspectRatio(3 / 2, contentMode: .fit)
                .overlay(alignment: .bottomLeading) { FlagThumb(code: country.code) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(country.name)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
                if painted {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.ink)
                        .padding(3)
                        .background(Theme.signal, in: .circle)
                }
            }
            if !why.isEmpty {
                Text(why.joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(Theme.haze)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, -3)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([country.spokenName] + why + (painted ? ["coloured from memory"] : [])).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

/// A to Z down the edge. Touch and slide to jump.
private struct LetterScrubber: View {
    let letters: [String]
    let jump: (String) -> Void
    @State private var current: String?

    var body: some View {
        GeometryReader { geo in
            let row = min(20, geo.size.height / CGFloat(max(letters.count, 1)))
            VStack(spacing: 0) {
                ForEach(letters, id: \.self) { l in
                    Text(l)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(current == l ? Theme.paper : Theme.haze)
                        .frame(width: 20, height: row)
                        .background(current == l ? Theme.ink : .clear, in: .rect(cornerRadius: 4))
                }
            }
            .frame(width: 30)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let i = min(max(Int(v.location.y / row), 0), letters.count - 1)
                        guard letters.indices.contains(i), current != letters[i] else { return }
                        current = letters[i]
                        jump(letters[i])
                    }
                    .onEnded { _ in current = nil }
            )
            .sensoryFeedback(.selection, trigger: current) { _, new in new != nil }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(width: 30)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }
}
