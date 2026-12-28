import SwiftUI

struct FlaggleHome: View {
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var playing: Difficulty? = Difficulty(rawValue: UserDefaults.standard.integer(forKey: "play"))
    @State private var header = Cloth.any()

    /// An embroidered patch for each level, and a ribbon to go over it, from Tools/make_patches.swift.
    private static let patches = Dictionary(uniqueKeysWithValues: (Difficulty.allCases.map(\.stamp) + ["flawless"]).map { name in
        (name, Atlas.url("levels/\(name)", "png").flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage())
    })

    /// Side by side where there is room for it, otherwise one above the other.
    private var across: Bool { (width == .regular || height == .compact) && !textSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PaintedFlag(cloth: header)
                    .frame(height: across ? 170 : 124) // so that all three levels are in view on a phone
                    .padding(.horizontal, -20)
                    .padding(.top, -26)
                    .padding(.bottom, -28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Flaggle")
                        .font(.bodoni(64, relativeTo: .largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text("Race the clock to match every name to its flag. Get one wrong and it costs you ten seconds and a chance.")
                        .font(.body)
                }
                let layout = across ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 12))
                layout {
                    ForEach(Difficulty.allCases) { d in
                        Button { Passage.turn { playing = d } } label: { card(d) }.buttonStyle(.plain)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .navigationTitle("") // the page says it, larger
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $playing) { d in
            FlaggleGame(difficulty: d) {
                playing = nil
                browse()
            }
        }
    }

    private func card(_ d: Difficulty) -> some View {
        let facts = "\(d.count) flags, \(d.limit) chances", best = progress.best(d).map { "Best \($0.total.clock)" }, flawless = progress.flawless(d)
        let layout = across ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            // The picture has room round it for its shadow, which the padding takes back.
            ZStack {
                patch(d.stamp)
                if flawless { patch("flawless") }
            }
            .frame(width: across ? 108 : 92, height: across ? 108 : 92)
            .padding(.horizontal, -8)
            .padding(.vertical, -6)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(d.name).font(.bodoni(34)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if let best, !across, !textSize.isAccessibilitySize { score(best) }
                }
                if across {
                    Text(facts).fontWeight(.medium)
                    Text(d.note)
                } else {
                    // A phone has less room, so it has one short sentence, and the game itself says how many chances there are.
                    Text("\(d.count) flags from \(d.pool)").foregroundStyle(Theme.haze)
                }
                if let best, textSize.isAccessibilitySize { score(best) }
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let best, across {
                Spacer(minLength: 0)
                score(best)
            }
        }
        .padding(.horizontal, across ? 18 : 15)
        .padding(.vertical, across ? 20 : 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.cloud, in: .rect(cornerRadius: 14))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["\(d.name), \(facts). \(d.note)", best, flawless ? "Flawless run" : nil].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    private func patch(_ name: String) -> some View { Image(uiImage: Self.patches[name] ?? UIImage()).resizable().interpolation(.high) }

    private func score(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1).fixedSize()
    }
}

extension Double {
    /// 83.4 becomes "1:23".
    var clock: String { let s = Int(self); return "\(s / 60):" + String(format: "%02d", s % 60) }
}
