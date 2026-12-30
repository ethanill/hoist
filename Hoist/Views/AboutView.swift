import SwiftUI

/// What Hoist is, how its text was checked, and where each flag's history and meanings come from.
struct AboutView: View {
    @State private var header = Cloth.any()
    /// Whether the list of what was read for each flag is open. It is long, so it stays closed until it is asked for.
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var textSize
    private let sources = Sources.shared
    private static let list = "flag by flag"

    var body: some View {
        ScrollViewReader { page in
            words(page)
        }
        .paperPage()
        .withoutBar()
    }

    private func words(_ page: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28, pinnedViews: .sectionHeaders) {
                HeaderFlag(cloth: $header)
                    .frame(height: 190)
                    .padding(.horizontal, -20)
                    .padding(.bottom, -34)
                ForEach(sources.about, id: \.self) { s in
                    VStack(alignment: .leading, spacing: 8) {
                        if s == sources.about.first {
                            Text(s.title).font(.bodoni(54, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                        } else {
                            heading(s.title)
                        }
                        Text(s.text).lineSpacing(4)
                        if s == sources.about.first { Text(credit).tint(Theme.ink) }
                        if let l = s.link { OutsideLink(link: l).padding(.top, 2) }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    heading("References")
                    ForEach(sources.main, id: \.self) { s in
                        VStack(alignment: .leading, spacing: 3) {
                            OutsideLink(link: s).fontWeight(.semibold)
                            Text(s.about ?? "").font(.subheadline).foregroundStyle(Theme.haze)
                        }
                    }
                }
                Section {
                    if open {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Atlas.shared.countries) { c in
                                if c.code != Atlas.shared.countries[0].code { Divider().overlay(Theme.line) }
                                FlagSources(country: c, links: sources.flags[c.code] ?? [])
                            }
                        }
                        .padding(.top, -28)
                    }
                } header: {
                    byFlag(page)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
    }

    /// Opens and closes the list, and stays in view while that is open, so that it can be closed from anywhere in it.
    private func byFlag(_ page: ScrollViewProxy) -> some View {
        Button {
            withAnimation(still ? nil : .snappy) { open.toggle() }
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Flag by flag").font(.bodoni(24))
                    // Very large text would leave little room for the list below it.
                    if !open || !textSize.isAccessibilitySize {
                        Text("What was read for each flag, besides the World Factbook.").font(.subheadline).foregroundStyle(Theme.haze)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down").fontWeight(.semibold).rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.vertical, 16)
            .background(Theme.paper.padding(.horizontal, -4))
            // A line above and one below. On its own in a row, a divider would stand upright.
            .overlay {
                VStack {
                    Divider().overlay(Theme.line)
                    Spacer()
                    Divider().overlay(Theme.line)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .id(Self.list)
        .onChange(of: open) {
            // It is at the end of the page, where there is little room to see that it has opened.
            withAnimation(still ? nil : .snappy) { page.scrollTo(Self.list, anchor: open ? .center : .bottom) }
        }
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(open ? "Expanded" : "Collapsed")
    }

    /// Who built it, with the name a link.
    private var credit: AttributedString {
        var name = AttributedString(sources.by.title)
        name.link = sources.by.url
        name.underlineStyle = Text.LineStyle(pattern: .solid, color: Theme.haze)
        return AttributedString("\(sources.by.about ?? "") ") + name
    }

    private func heading(_ s: String) -> some View {
        Text(s).font(.bodoni(28)).accessibilityAddTraits(.isHeader)
    }
}

private struct FlagSources: View {
    let country: Country
    let links: [Sources.Link]

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            FlagThumb(code: country.code).frame(width: 56, height: 38, alignment: .topLeading).padding(.top, 3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(country.name).font(.headline).padding(.bottom, 2)
                ForEach(links, id: \.self) { l in
                    OutsideLink(link: l)
                        .font(.subheadline)
                        .padding(.vertical, 5)
                        .contentShape(.rect)
                        .accessibilityLabel("\(l.title), \(country.spokenName)")
                }
            }
        }
        .padding(.vertical, 12)
    }
}

/// Opens in the browser. Underlined, since colour belongs to the flags.
private struct OutsideLink: View {
    let link: Sources.Link

    var body: some View {
        Link(destination: link.url) {
            Text(link.title).underline(color: Theme.haze).multilineTextAlignment(.leading)
        }
        .tint(Theme.ink)
    }
}
