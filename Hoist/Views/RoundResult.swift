import SwiftUI

/// The end of a round against the clock. The flags on it lead to their own pages, and its stamps to the passport. Going back from either
/// returns to the results as they were left.
struct RoundResult: View {
    /// What the player did to a flag, what goes before the wrong answers, and what is said of a best time.
    struct Words { let done, said, fastest: String }
    /// How the flags of a round went, and what goes before its wrong answers.
    struct Sheet { let marks: [FlaggleRound.Marked], tried: String }

    let title: String
    let how: Text
    let sheets: [Sheet]
    var stamps: [String] = []
    /// The name of a map or a game with no mistakes in it.
    var flawless: String?
    /// The Gauntlet has opened with this round.
    var opens = false
    /// The map to show below the mistakes, if there was one.
    var map: FinishedMap?
    /// Leaves for the Flags tab.
    let browse: () -> Void
    let again: () -> Void
    let done: () -> Void

    @State private var reading: [FlagStep] = []
    @State private var passport = false

    var body: some View {
        NavigationStack(path: $reading) {
            ResultPage(result: self, passport: { passport = true }) { c in Passage.turn(.pageOwn) { reading.append(.flag(c)) } }
                // Set here and not inside, or the sizes the page works out for itself would not keep to it.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .paperPage()
                .withoutBar()
                .navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $reading) }
                .fullScreenCover(isPresented: $passport) { NavigationStack { PassportView { passport = false } } }
        }
    }

    /// Says what a time is made of.
    static func how(_ score: Score, then more: String) -> Text {
        let slips =
            score.mistakes == 0
            ? " without a single mistake. Flawless."
            : ". That's \(score.seconds.clock) on the clock, plus \(score.mistakes * 10) seconds for \(Count.mistakes(score.mistakes))."
        return Text(score.mistakes == 0 ? "" : "Your time: ") + Text(score.total.clock).bold() + Text(slips + more)
    }

    /// The flags that went one way, in the order they were laid out. One that was in several rounds is with its worst, and a mistake in
    /// each is worth seeing.
    static func sorted(_ sheets: [Sheet], _ mark: FlaggleRound.Mark) -> [(sheet: Int, marked: FlaggleRound.Marked)] {
        let all = sheets.enumerated().flatMap { i, s in s.marks.map { (sheet: i, marked: $0) } }
        if mark == .mixed { return all.filter { $0.marked.mark == .mixed } }
        var seen = Set(all.filter { $0.marked.mark == .mixed || mark == .right && $0.marked.mark == .missed }.map(\.marked.flag))
        return all.filter { $0.marked.mark == mark && seen.insert($0.marked.flag).inserted }
    }
}

extension RoundResult {
    /// After a round of one game, which for Orienteering is `on` a map. There is no score when too many mistakes ended it. `flawless` is what
    /// to say had no mistakes in it. A pair in False Flag is only shown once, so not all of them may have been got by the end.
    init(
        round: some GameRound, ending: Play.Ending, on region: Region? = nil, flawless: String? = nil, words: Words,
        browse: @escaping () -> Void, again: @escaping () -> Void, done: @escaping () -> Void
    ) {
        let all = round.size, some = "\(round.got) of \(all)"
        self.init(
            title: ending.score == nil
                ? "Out of chances"
                : ending.isBest
                    ? "New best time!" : round.got == all ? "All \(all) \(words.done)!" : "\(some) \(words.done)",
            how: ending.score.map { Self.how($0, then: ending.isBest ? " \(words.fastest)" : "") }
                ?? Text("You \(words.done) \(some) before your chances ran out. Go again?"),
            sheets: [Sheet(marks: round.sheet, tried: words.said)], stamps: ending.stamps,
            flawless: ending.score?.mistakes == 0 ? flawless ?? region?.name : nil,
            opens: ending.opens, map: region.map { FinishedMap(region: $0, sheet: round.sheet) }, browse: browse, again: again, done: done)
    }
}

/// What the page says: the time, then the flags in groups, with the mistakes first and together.
private struct ResultPage: View {
    let result: RoundResult
    let passport: () -> Void
    let open: (Country) -> Void

    @Environment(\.horizontalSizeClass) private var width
    @ScaledMetric(relativeTo: .footnote) private var text: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var narrowest: CGFloat = 95

    var body: some View {
        let wide = width == .regular, stamps = result.stamps, flawless = result.flawless
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(result.title).font(.bodoni(39)).accessibilityAddTraits(.isHeader)
                result.how.font(.body).padding(.top, 8)
                if !stamps.isEmpty {
                    Button(action: passport) { StampNotice(ids: stamps, flawless: flawless) }.buttonStyle(.plain).padding(.top, 18)
                } else if flawless != nil {
                    StampNotice(ids: [], flawless: flawless).padding(.top, 18)
                }  // nothing in the passport to go and see
                if result.opens { GauntletNotice().padding(.top, stamps.isEmpty && flawless == nil ? 18 : 10) }
                group(.mixed, "mixed up") { flags in
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: wide ? 2 : 1),
                        alignment: .leading, spacing: 20
                    ) {
                        ForEach(flags) { m in link(m) { Mistake(marked: m.marked, tried: m.tried) } }
                    }
                }
                result.map.padding(.top, 26)
                // Side by side only where the words have room beside the button.
                let onward = wide ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                onward {
                    Text("Pick any flag to learn more about it and improve your skills.").font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        Passage.turn(to: result.browse)
                    } label: {
                        Label("Browse all flags", systemImage: "flag").padding(.horizontal, 16)
                    }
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
                Button("Done", action: result.done).buttonStyle(QuietButton())
                Button("Play again", action: result.again).buttonStyle(FilledButton())
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(Theme.paper)
        }
    }

    private struct Entry: Identifiable { let id: String, marked: FlaggleRound.Marked, tried: String }

    /// The heading is only worth having when there is another group to tell this one from.
    @ViewBuilder private func group(_ mark: FlaggleRound.Mark, _ words: String, @ViewBuilder _ content: ([Entry]) -> some View) -> some View
    {
        let sheets = result.sheets
        let flags = RoundResult.sorted(sheets, mark).map {
            Entry(id: "\($0.sheet)\($0.marked.flag)", marked: $0.marked, tried: sheets[$0.sheet].tried)
        }
        let alone = !sheets.contains { $0.marks.contains { $0.mark != mark } }
        if !flags.isEmpty {
            if !alone {
                HStack(spacing: 9) {
                    MarkBadge(mark: mark)
                    Text("\(flags.count) \(words)").font(.bodoni(26, relativeTo: .title2))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
            }
            content(flags).padding(.top, alone ? 22 : 14)
        }
    }

    private func plain(_ flags: [Entry]) -> some View {
        let wide = width == .regular
        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: wide ? narrowest * 1.4 : narrowest), spacing: wide ? 20 : 14, alignment: .top)],
            spacing: wide ? 26 : 20
        ) {
            ForEach(flags) { m in
                link(m) {
                    VStack(alignment: .leading, spacing: 7) {
                        Color.clear.aspectRatio(3 / 2, contentMode: .fit)
                            .overlay(alignment: .bottomLeading) { FlagThumb(code: m.marked.flag) }
                        Text(Atlas.shared[m.marked.flag].spokenName).font(.system(size: wide ? text + 2 : text, weight: .semibold))
                            .underline(color: Theme.haze)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func link(_ m: Entry, @ViewBuilder _ label: () -> some View) -> some View {
        Button {
            open(Atlas.shared[m.marked.flag])
        } label: {
            label().contentShape(.rect)
        }.buttonStyle(.plain)
            .accessibilityHint("Opens its page")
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
        .accessibilityLabel(
            ([name, "\(tried) \(marked.said.map { Atlas.shared[$0].spokenName }.formatted())"] + tells).joined(separator: ". "))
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
        Image(systemName: name).font(.system(size: size * 0.53, weight: .heavy)).foregroundStyle(Theme.paper)
            .frame(width: size, height: size).background(color, in: .circle)
    }
}
