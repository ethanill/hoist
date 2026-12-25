import SwiftUI

struct IndexView: View {
    @Environment(Progress.self) private var progress
    @State private var query = UserDefaults.standard.string(forKey: "search") ?? ""
    @State private var continent: String?
    @State private var header = Cloth.any()
    @State private var about = UserDefaults.standard.string(forKey: "open") == "about"
    @State private var path: [Country] = UserDefaults.standard.string(forKey: "open").flatMap(Atlas.shared.find).map { [$0] } ?? []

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
        Passage.turn(.pageOwn, keepsTabs: true) { path.append(c) }
    }

    var body: some View {
        let results = results
        let sections = Dictionary(grouping: results.named, by: \.letter).sorted { $0.key < $1.key }.map { (letter: $0.key, flags: $0.value) }
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    if sought.isEmpty, continent == nil {
                        PaintedFlag(cloth: header)
                            .frame(height: 190)
                            .frame(maxWidth: 520)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, 26) // clear of the A to Z strip
                            .padding(.top, -6)
                            .accessibilityHidden(true)
                    }
                    LazyVStack(alignment: .leading, spacing: 26) {
                        ForEach(sections, id: \.letter) { section in
                            LetterSection(letter: section.letter, flags: section.flags, painted: progress.painted, open: open)
                                .id(section.letter)
                        }
                        if !results.showing.isEmpty {
                            FoundSection(hits: results.showing, sought: sought, insteadOf: results.insteadOf, painted: progress.painted, open: open)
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
                        ContentUnavailableView("No flag matches “\(sought)”", systemImage: "flag.slash",
                                               description: Text(continent.map { "You are only searching \($0). Choose All continents to widen the search." }
                                                   ?? "Try a country, a capital, or something on a flag, such as bird, green star or cross."))
                    }
                }
            }
            .paperPage()
            .navigationTitle(continent ?? "Flags of the world")
            .navigationBarTitleDisplayMode(.inline)
            // Always shown: if it collapsed, the A to Z strip would move under the finger.
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Country, capital or symbol")
            .toolbar {
                ToolbarItem(placement: .principal) { PageTitle(continent ?? "Flags of the world") }
                ToolbarItem(placement: .topBarLeading) {
                    Button { Passage.turn(keepsTabs: true) { about = true } } label: { Label("About Hoist", systemImage: "info.circle") }
                }
                ToolbarItem(placement: .topBarTrailing) { Menu {
                    Picker("Continent", selection: $continent) {
                        Text("All continents").tag(String?.none)
                        ForEach(Self.continents, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                } label: {
                    Label("Continent", systemImage: continent == nil ? "globe" : "globe.badge.chevron.backward")
                } }
            }
            .navigationDestination(for: Country.self) { FlagDetail(country: $0) }
            .navigationDestination(isPresented: $about) { AboutView() }
        }
    }
}

private struct LetterSection: View {
    let letter: String
    let flags: [Country]
    let painted: Set<String>
    let open: (Country) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(letter)
                .font(.bodoni(46, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .frame(width: 28, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: IndexCell.columns, alignment: .leading, spacing: 16) {
                ForEach(flags) { c in
                    Button { open(c) } label: { IndexCell(country: c, painted: painted.contains(c.code)) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Flags that show what was searched for, each with the thing that matched.
private struct FoundSection: View {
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
            LazyVGrid(columns: IndexCell.columns, alignment: .leading, spacing: 18) {
                ForEach(hits) { h in
                    Button { open(h.country) } label: { IndexCell(country: h.country, painted: painted.contains(h.country.code), why: h.why) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, -14) // there is no A to Z strip beside a search
    }
}

private struct IndexCell: View {
    static let columns = [GridItem(.adaptive(minimum: 88, maximum: 170), spacing: 14, alignment: .top)]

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
