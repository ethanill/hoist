import SwiftUI

/// What Hoist is, how its text was checked, and where each flag's history and meanings come from.
struct AboutView: View {
    @State private var header = Cloth.any()
    private let sources = Sources.shared

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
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
                    heading("Main sources")
                    ForEach(sources.main, id: \.self) { s in
                        VStack(alignment: .leading, spacing: 3) {
                            OutsideLink(link: s).fontWeight(.semibold)
                            Text(s.about ?? "").font(.subheadline).foregroundStyle(Theme.haze)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Flag by flag")
                    Text("What was read for each flag, besides the World Factbook.").lineSpacing(4)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Atlas.shared.countries) { c in
                        Divider().overlay(Theme.line)
                        FlagSources(country: c, links: sources.flags[c.code] ?? [])
                    }
                }
                .padding(.top, -14)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .withoutBar()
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
