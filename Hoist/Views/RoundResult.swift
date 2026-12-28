import SwiftUI

/// The page at the end of a round against the clock: the time, then the flags in groups, with the mistakes first and together.
struct RoundResult: View {
    /// What the player did to a flag, what goes before the wrong answers, and what is said of a best time.
    struct Words { let done, said, fastest: String }

    let round: FlaggleRound
    /// Missing when too many mistakes ended the round.
    let score: Score?
    let isBest: Bool
    var stamps: [String] = []
    let words: Words
    /// Something to show below the mistakes.
    var picture: AnyView?
    var passport: () -> Void = {}
    let open: (Country) -> Void
    let browse: () -> Void
    let again: () -> Void
    let done: () -> Void

    @Environment(\.horizontalSizeClass) private var width
    @ScaledMetric(relativeTo: .footnote) private var text: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var narrowest: CGFloat = 95

    var body: some View {
        let wide = width == .regular
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(score == nil ? "Out of chances" : isBest ? "New best time!" : "All \(round.flags.count) \(words.done)!").font(.bodoni(39)).accessibilityAddTraits(.isHeader)
                how.font(.body).padding(.top, 8)
                if !stamps.isEmpty { Button(action: passport) { StampNotice(ids: stamps) }.buttonStyle(.plain).padding(.top, 18) }
                group(.mixed, "mixed up") { flags in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: wide ? 2 : 1), alignment: .leading, spacing: 20) {
                        ForEach(flags, id: \.flag) { m in link(m) { Mistake(marked: m, tried: words.said) } }
                    }
                }
                if let picture { picture.padding(.top, 26) }
                // Side by side only where the words have room beside the button.
                let onward = wide ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                onward {
                    Text("Pick any flag to learn more about it and improve your skills.").font(.body).frame(maxWidth: .infinity, alignment: .leading)
                    Button { Passage.turn(to: browse) } label: { Label("Browse all flags", systemImage: "flag").padding(.horizontal, 16) }
                        .buttonStyle(QuietButton())
                        .fixedSize(horizontal: wide, vertical: true)
                }
                .padding(.top, 24)
                group(.missed, "not reached", plain)
                group(.right, "right first try", plain)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button("Done", action: done).buttonStyle(QuietButton())
                Button("Play again", action: again).buttonStyle(FilledButton())
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(Theme.paper)
        }
    }

    private var how: Text {
        guard let score else {
            return Text("You \(words.done) \(round.matched.count) of \(round.flags.count) before your chances ran out. Go again?")
        }
        let slips = score.mistakes == 0 ? " without a single mistake. Flawless." :
            ". That's \(score.seconds.clock) on the clock, plus \(score.mistakes * 10) seconds for \(score.mistakes == 1 ? "1 mistake" : "\(score.mistakes) mistakes")."
        return Text(score.mistakes == 0 ? "" : "Your time: ") + Text(score.total.clock).bold() + Text(slips + (isBest ? " \(words.fastest)" : ""))
    }

    /// The flags that went one way, in the order they were laid out. The heading is only worth having when there is another group to tell this one from.
    @ViewBuilder private func group(_ mark: FlaggleRound.Mark, _ words: String, @ViewBuilder _ content: ([FlaggleRound.Marked]) -> some View) -> some View {
        let sheet = round.sheet, flags = sheet.filter { $0.mark == mark }
        if !flags.isEmpty {
            if flags.count < sheet.count {
                HStack(spacing: 9) {
                    MarkBadge(mark: mark)
                    Text("\(flags.count) \(words)").font(.bodoni(26, relativeTo: .title2))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
            }
            content(flags).padding(.top, flags.count < sheet.count ? 14 : 22)
        }
    }

    private func plain(_ flags: [FlaggleRound.Marked]) -> some View {
        let wide = width == .regular
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: wide ? narrowest * 1.4 : narrowest), spacing: wide ? 20 : 14, alignment: .top)], spacing: wide ? 26 : 20) {
            ForEach(flags, id: \.flag) { m in
                link(m) {
                    VStack(alignment: .leading, spacing: 7) {
                        Color.clear.aspectRatio(3 / 2, contentMode: .fit).overlay(alignment: .bottomLeading) { FlagThumb(code: m.flag) }
                        Text(Atlas.shared[m.flag].spokenName).font(.system(size: wide ? text + 2 : text, weight: .semibold)).underline(color: Theme.haze)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func link(_ m: FlaggleRound.Marked, @ViewBuilder _ label: () -> some View) -> some View {
        Button { open(Atlas.shared[m.flag]) } label: { label().contentShape(.rect) }.buttonStyle(.plain).accessibilityHint("Opens its page")
    }
}

/// A flag that was mixed up: whose it is, what it was taken for, and how to tell the two apart where that is known.
private struct Mistake: View {
    let marked: FlaggleRound.Marked
    let tried: String

    var body: some View {
        let name = Atlas.shared[marked.flag].spokenName, tells = marked.said.compactMap { LookAlike.tell(marked.flag, $0) }
        HStack(alignment: .top, spacing: 14) {
            flag(marked.flag, 116, 78).frame(width: 116, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline).underline(color: Theme.haze)
                Text(tried).font(.subheadline)
                ForEach(marked.said, id: \.self) { code in
                    HStack(spacing: 7) {
                        flag(code, 26, 17).frame(width: 26)
                        Text(Atlas.shared[code].spokenName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.wrong)
                    }
                }
                ForEach(tells, id: \.self) { Text($0).font(.footnote).foregroundStyle(Theme.haze).padding(.top, 2) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([name, "\(tried) \(marked.said.map { Atlas.shared[$0].spokenName }.formatted())"] + tells).joined(separator: ". "))
    }

    /// As large as fits.
    private func flag(_ code: String, _ width: CGFloat, _ height: CGFloat) -> some View {
        let aspect = Atlas.shared[code].aspect, w = min(width, height * aspect)
        return FlagThumb(code: code).frame(width: w, height: w / aspect)
    }
}

/// How a flag went: a tick, a cross or an empty circle.
struct MarkBadge: View {
    let mark: FlaggleRound.Mark
    var size: CGFloat = 19

    var body: some View {
        Group {
            switch mark {
            case .right: glyph("checkmark", Theme.right)
            case .mixed: glyph("xmark", Theme.wrong)
            case .missed: Circle().strokeBorder(Theme.haze, lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func glyph(_ name: String, _ color: Color) -> some View {
        Image(systemName: name).font(.system(size: size * 0.53, weight: .heavy)).foregroundStyle(Theme.paper).frame(width: size, height: size).background(color, in: .circle)
    }
}
