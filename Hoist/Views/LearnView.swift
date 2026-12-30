import SwiftUI

/// True Colours: the flag of the day, and any other to colour from memory.
struct LearnView: View {
    @Environment(Progress.self) private var progress
    @State private var colouring: Country? = UserDefaults.standard.string(forKey: "colour").flatMap(Atlas.shared.find)
    @State private var today = Atlas.shared.today()

    private var total: Int { Atlas.shared.countries.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                todayFlag
                row("Colour a surprise flag", "\(progress.painted.count) of \(total) in your collection", "paintbrush.pointed") {
                    let c = Atlas.shared.countries.filter { !progress.painted.contains($0.code) }.randomElement() ?? today
                    Passage.turn(.only(.blank)) { colouring = c }
                }
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .navigationTitle("True Colours")
        .toolbar { ToolbarItem(placement: .principal) { PageTitle("True Colours") } }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $colouring) { ColourSession(first: $0).tellsOfStamps() }
    }

    /// The day's flag, blank. Tapping anywhere on it starts colouring.
    private var todayFlag: some View {
        let sheet = PaintSheet(Atlas.shared.drawing(today.code))
        let done = progress.painted.contains(today.code)
        return Button {
            Passage.turn(.only(.blank)) { colouring = today }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                Text(done ? "\(today.spokenName), from memory. Nice work." : "Can you colour \(today.spokenName) from memory?")
                    .font(.bodoni(38, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Group {
                    if done {
                        PaintedFlag(cloth: .country(today.code)).frame(height: 220).padding(.horizontal, -20).accessibilityHidden(true)
                    } else {
                        VectorCanvas(size: sheet.drawing.art.size) { sheet.draw(in: $0, paint: [:]) }
                            .aspectRatio(sheet.drawing.art.aspect, contentMode: .fit)
                    }
                }
                .frame(maxHeight: 260)
                .frame(maxWidth: .infinity)
                Text(done ? "Come back tomorrow for a new one." : "Today's flag. Give it a go.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.haze)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ detail: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon).font(.title2).foregroundStyle(Theme.ink).frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Theme.haze).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Name That Flag: see the flag, name it to yourself, turn the card, say whether you knew it.
struct Flashcards: View {
    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var card: Country = Atlas.shared.today()
    @State private var turned = false
    @State private var recent: [String] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)
                FlagCanvas(drawing: Atlas.shared.drawing(card.code))
                    .frame(maxHeight: 280)
                    .padding(.horizontal, 24)
                    .id(card.code)
                    .accessibilityLabel(turned ? "Flag of \(card.spokenName)" : FlagWords.describe(card.code))
                VStack(spacing: 8) {
                    if turned {
                        Text(card.spokenName).font(.bodoni(44, relativeTo: .largeTitle)).multilineTextAlignment(.center)
                        Text(card.parts.first.map { "\($0.title). \($0.text)" } ?? "").font(.subheadline).multilineTextAlignment(.center)
                    } else {
                        Text("Whose flag is this?").font(.bodoni(32)).foregroundStyle(Theme.haze)
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 28)
                .frame(minHeight: 130, alignment: .top)
                Spacer(minLength: 0)
                Group {
                    if turned {
                        HStack(spacing: 12) {
                            Button("Not yet") { answer(false) }.buttonStyle(QuietButton())
                            Button("I knew it") { answer(true) }.buttonStyle(FilledButton())
                        }
                    } else {
                        Button("Show the answer") { turned = true }.buttonStyle(FilledButton())
                    }
                }
                .padding(20)
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .paperPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { Passage.turn { dismiss() } } }
                ToolbarItem(placement: .principal) {
                    GameTitle("Name That Flag", "\(progress.learningCount) learning, \(progress.knownCount) known")
                }
            }
            .onAppear { deal() }
        }
    }

    private func answer(_ knew: Bool) {
        progress.answer(card.code, knew: knew)
        deal()
    }

    /// Lower boxes are far more likely, and nothing repeats within ten cards.
    private func deal() {
        recent = (recent + [card.code]).suffix(10)
        let weights = [8, 5, 3, 1]
        let pool = Atlas.shared.countries.filter { !recent.contains($0.code) }.flatMap { c in
            Array(repeating: c, count: weights[progress.box(c.code)])
        }
        card = pool.randomElement()!
        turned = false
    }
}

/// Describes a flag for VoiceOver without naming the country.
enum FlagWords {
    static func describe(_ code: String) -> String {
        let kit = Atlas.shared.kit[code]!
        var names: [String] = []
        for c in kit.palette where !names.contains(c.name) { names.append(c.name) }
        return "Flag in \(names.formatted(.list(type: .and)))" + (kit.motif > 0 ? ", with an emblem" : "")
    }
}
