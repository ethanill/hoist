import SwiftUI

struct FlaggleHome: View {
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @State private var playing: Difficulty? = Difficulty(rawValue: UserDefaults.standard.integer(forKey: "play"))
    @State private var samples: [Difficulty: [String]] = [:]
    @State private var header = Cloth.any()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    PaintedFlag(cloth: header)
                        .frame(height: 170)
                        .padding(.horizontal, -20)
                        .padding(.bottom, -34)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Flaggle")
                            .font(.bodoni(64, relativeTo: .largeTitle))
                            .accessibilityAddTraits(.isHeader)
                        Text("The flags are jumbled up and the names run from A to Z. Drag each name onto its flag. The clock is running. Every mistake adds ten seconds and costs you a chance: you have five in an easy round, and ten in the others.")
                            .font(.body)
                    }
                    ForEach(Difficulty.allCases) { d in
                        Button { Passage.turn { playing = d } } label: { card(d) }.buttonStyle(.plain)
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(20)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .paperPage()
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                guard samples.isEmpty else { return }
                for d in Difficulty.allCases { samples[d] = FlaggleRound(d, from: Atlas.shared.countries).flags }
            }
            .fullScreenCover(item: $playing) { d in
                FlaggleGame(difficulty: d) {
                    playing = nil
                    browse()
                }
            }
        }
    }

    /// Each level is shown as what it is: that many flags, from the countries it uses.
    private func card(_ d: Difficulty) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(d.name).font(.bodoni(34))
                Text("\(d.count) flags").font(.subheadline).foregroundStyle(Theme.haze)
                Spacer()
                if let b = progress.best(d) {
                    Text("Best \(b.total.clock)").font(.subheadline.weight(.medium)).monospacedDigit()
                }
            }
            Text(d.note).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            let columns = d == .easy ? 5 : 9
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: columns), alignment: .leading, spacing: 5) {
                ForEach(samples[d] ?? [], id: \.self) { code in
                    Color.clear.aspectRatio(3 / 2, contentMode: .fit).overlay { FlagThumb(code: code) }
                }
            }
        }
        .padding(16)
        .background(Theme.cloud, in: .rect(cornerRadius: 14))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(d.name), \(d.count) flags. \(d.note)" + (progress.best(d).map { ", best \($0.total.clock)" } ?? ""))
        .accessibilityAddTraits(.isButton)
    }
}

extension Double {
    /// 83.4 becomes "1:23".
    var clock: String { let s = Int(self); return "\(s / 60):" + String(format: "%02d", s % 60) }
}
