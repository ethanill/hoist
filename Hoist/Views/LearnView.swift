import SwiftUI

struct LearnView: View {
    enum Activity: String, Identifiable { case cards, pairs; var id: String { rawValue } }

    @Environment(Progress.self) private var progress
    @State private var colouring: Country? = UserDefaults.standard.string(forKey: "colour").flatMap(Atlas.shared.find)
    @State private var activity = Activity(rawValue: UserDefaults.standard.string(forKey: "activity") ?? "")
    @State private var today = Atlas.shared.today()

    private var total: Int { Atlas.shared.countries.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                todayFlag
                VStack(alignment: .leading, spacing: 0) {
                    row("Colour a surprise flag", "\(progress.painted.count) of \(total) in your collection", "paintbrush.pointed") {
                        let c = Atlas.shared.countries.filter { !progress.painted.contains($0.code) }.randomElement() ?? today
                        Passage.turn(.only(.blank)) { colouring = c }
                    }
                    Divider().overlay(Theme.line)
                    row("Flashcards", "\(progress.knownCount) of \(total) known. Get a flag right three times running to bank it. Miss it and it'll be back.", "rectangle.on.rectangle.angled") { Passage.turn { activity = .cards } }
                    Divider().overlay(Theme.line)
                    row("Look-alikes", "Chad or Romania? \(LookAlike.all.count) pairs that fool people, and how to tell them apart.", "equal.circle") { Passage.turn { activity = .pairs } }
                }
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .navigationTitle("Learn")
        .toolbar { ToolbarItem(placement: .principal) { PageTitle("Learn") } }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $colouring) { ColourSession(first: $0).tellsOfStamps() }
        .fullScreenCover(item: $activity) { a in
            Group {
                switch a {
                case .cards: Flashcards()
                case .pairs: LookAlikeQuiz()
                }
            }
            .tellsOfStamps()
        }
    }

    /// The day's flag, blank. Tapping anywhere on it starts colouring.
    private var todayFlag: some View {
        let sheet = PaintSheet(Atlas.shared.drawing(today.code))
        let done = progress.painted.contains(today.code)
        return Button { Passage.turn(.only(.blank)) { colouring = today } } label: {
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

/// See the flag, name it to yourself, turn the card, say whether you knew it.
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
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Text("\(progress.learningCount) learning, \(progress.knownCount) known").font(.subheadline).foregroundStyle(Theme.haze)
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
        let pool = Atlas.shared.countries.filter { !recent.contains($0.code) }.flatMap { c in Array(repeating: c, count: weights[progress.box(c.code)]) }
        card = pool.randomElement()!
        turned = false
    }
}

/// Two flags that look alike, one name. The answer always comes with the way to tell them apart.
struct LookAlikeQuiz: View {
    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var deck = LookAlike.all.shuffled()
    @State private var i = 0
    @State private var right = 0
    /// How many were right since the last miss.
    @State private var run = 0
    @State private var picked: String?
    @State private var order: [String] = []
    @State private var asked = ""

    private var pair: LookAlike { deck[i] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(i < deck.count && !asked.isEmpty ? "Which one is \(Atlas.shared[asked].spokenName)?" : "")
                    .font(.bodoni(38, relativeTo: .largeTitle))
                    .multilineTextAlignment(.center)
                    .padding(.top, 16)
                Spacer(minLength: 0)
                ForEach(order, id: \.self) { code in
                    Button { pick(code) } label: {
                        VStack(spacing: 8) {
                            FlagCanvas(drawing: Atlas.shared.drawing(code))
                                .frame(maxHeight: 170)
                                .opacity(picked == nil || code == asked ? 1 : 0.35)
                            HStack(spacing: 6) {
                                if picked != nil {
                                    Image(systemName: code == asked ? "checkmark" : "xmark").accessibilityHidden(true)
                                    Text(Atlas.shared[code].spokenName)
                                }
                            }
                            .font(.headline)
                            .foregroundStyle(code == asked ? Theme.right : Theme.haze)
                            .frame(height: 22)
                        }
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(picked == nil) // .disabled would wash out the right answer
                    .accessibilityLabel(picked == nil ? FlagWords.describe(code) : Atlas.shared[code].spokenName)
                }
                Text(picked == nil ? " " : (picked == asked ? "Yes! " : "Caught out. ") + pair.tell)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 72, alignment: .top)
                Spacer(minLength: 0)
                Button("Next pair") { i = (i + 1) % deck.count; ask() }
                    .buttonStyle(FilledButton())
                    .disabled(picked == nil)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .paperPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Text("\(right) right, pair \(i + 1) of \(deck.count)").font(.subheadline).foregroundStyle(Theme.haze)
                }
            }
            .sensoryFeedback(trigger: picked) { _, new in new == nil ? nil : new == asked ? .success : .error }
            .onAppear { if order.isEmpty { ask() } }
        }
    }

    private func ask() {
        picked = nil
        order = [pair.a, pair.b].shuffled()
        asked = order.randomElement()!
    }

    private func pick(_ code: String) {
        guard picked == nil else { return }
        picked = code
        guard code == asked else { return run = 0 }
        right += 1
        run += 1
        progress.ran(run)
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
