import SwiftUI
import UniformTypeIdentifiers

/// New Nation: the stripes of one flag, the colours of another, the emblem of a third.
struct GeneratorView: View {
    @Binding var recipe: Recipe
    @Binding var locked: Set<Mixer.Slot>

    @Environment(Progress.self) private var progress
    @State private var opened: Country?
    @State private var shuffles = 0
    /// The design while its painting covers the real thing.
    @State private var painting: Recipe?
    @Environment(\.accessibilityReduceMotion) private var still

    static func first() -> Recipe {
        // Open on a flag with an emblem: it shows off the idea, and is quick to check.
        var rng = SystemRandomNumberGenerator()
        while true {
            let r = Mixer.deal(nil, keeping: [], using: &rng)
            if r.emblem != nil, Mixer.realFlag(r) == nil { return r }
        }
    }

    private var isSaved: Bool { progress.designs.contains(recipe) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                MixedFlag(recipe: recipe)
                    .opacity(painting == nil ? 1 : 0)
                    .animation(painting == nil ? .easeIn(duration: 0.3).delay(0.15) : nil, value: painting)
                    .frame(maxHeight: 230)
                    .overlay {
                        PaintedFlag(cloth: painting.map(Cloth.design))
                            .padding(.horizontal, -28)
                            .padding(.vertical, -20)
                            .accessibilityHidden(true)
                    }
                    .task(id: shuffles) {
                        guard painting != nil else { return }
                        try? await Task.sleep(for: .seconds(1.1))
                        if !Task.isCancelled { painting = nil }
                    }
                    .accessibilityLabel("Invented flag of \(Mixer.name(recipe))")
                Text(Mixer.name(recipe))
                    .font(.bodoni(44, relativeTo: .largeTitle))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Lock the parts you love, then shuffle the rest.").font(.subheadline).foregroundStyle(Theme.haze)
                            .padding(.bottom, 6)
                        ingredient(.layout, "Layout", recipe.layout)
                        Divider().overlay(Theme.line)
                        ingredient(.colours, "Colours", recipe.colours)
                        Divider().overlay(Theme.line)
                        ingredient(.emblem, "Emblem", recipe.emblem)
                    }
                    meanings
                    if !progress.designs.isEmpty { gallery }
                }
                .padding(20)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .top) { PageFade() }
        }
        .foregroundStyle(Theme.ink)
        .safeAreaInset(edge: .bottom) {
            Button {
                shuffle()
            } label: {
                Label("Shuffle", systemImage: "shuffle")
            }
            .buttonStyle(FilledButton())
            .disabled(locked.count == 3)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(Theme.paper)
        }
        .paperPage()
        .navigationTitle("New Nation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { PageTitle("New Nation") }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    isSaved ? progress.remove(recipe) : progress.save(recipe)
                } label: {
                    Label(
                        isSaved ? "Remove from your inventions" : "Save to your inventions",
                        systemImage: isSaved ? "bookmark.fill" : "bookmark")
                }
                ShareLink(item: SharedFlag(recipe: recipe), preview: SharePreview("Flag of \(Mixer.name(recipe))", image: icon)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
        }
        .sheet(item: $opened) { c in
            FlagSheet(country: c)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: shuffles)
        .task { await Mixer.warmUp() }
        .tellsOfStamps()
    }

    private var icon: Image {
        Image(uiImage: Render.image(size: Mixer.size(recipe), width: 240, draw: Mixer.compose(recipe)))
    }

    private func shuffle() {
        var rng = SystemRandomNumberGenerator()
        recipe = Mixer.shuffled(recipe, keeping: locked, using: &rng)
        if !still { painting = recipe }
        shuffles += 1
    }

    private func ingredient(_ slot: Mixer.Slot, _ title: String, _ code: String?) -> some View {
        let isLocked = locked.contains(slot)
        return HStack(spacing: 14) {
            Button {
                opened = code.map { Atlas.shared[$0] }
            } label: {
                HStack(spacing: 14) {
                    Group {
                        if let code {
                            switch slot {
                            case .layout: FlagThumb(code: code)
                            case .colours:
                                HStack(spacing: 0) { ForEach(Atlas.shared.kit[code]!.palette, id: \.self) { Color($0) } }
                                    .clipShape(.rect(cornerRadius: 4))
                                    .frame(height: 34)
                                    .shadow(color: .black.opacity(0.28), radius: 0.6)
                            case .emblem: EmblemCrop(code: code).frame(width: 40, height: 40)
                            }
                        } else {
                            Image(systemName: "circle.slash").foregroundStyle(Theme.haze)
                        }
                    }
                    .frame(width: 58, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.subheadline).foregroundStyle(Theme.haze)
                        Text(code.map { Atlas.shared[$0].spokenName } ?? "None this time").font(.headline)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(code == nil)
            .accessibilityHint("Opens the flag it came from")
            Button {
                if isLocked { locked.remove(slot) } else { locked.insert(slot) }
            } label: {
                Image(systemName: isLocked ? "lock.fill" : "lock.open")
                    .font(.headline)
                    .foregroundStyle(isLocked ? Theme.paper : Theme.haze)
                    .frame(width: 44, height: 44)
                    .background(isLocked ? Theme.ink : .clear, in: .circle)
            }
            .accessibilityLabel(
                isLocked
                    ? "Unlock \(title.lowercased())" : "Keep \(slot == .colours ? "these" : "this") \(title.lowercased()) when shuffling")
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder private var meanings: some View {
        let all = Mixer.meanings(recipe)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("The real stories behind it").font(.bodoni(28)).accessibilityAddTraits(.isHeader)
                ForEach(all, id: \.self) { m in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(m.title), from \(Atlas.shared[m.source].spokenName)").font(.headline)
                        Text(m.text).font(.subheadline).lineSpacing(2)
                    }
                }
            }
        }
    }

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your inventions").font(.bodoni(28)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 14, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(progress.designs) { d in
                    Button {
                        recipe = d
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Color.clear.aspectRatio(3 / 2, contentMode: .fit).overlay(alignment: .bottomLeading) { MixedFlag(recipe: d) }
                            Text(Mixer.name(d)).font(.footnote.weight(.medium)).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { progress.remove(d) } }
                }
            }
        }
    }
}

struct MixedFlag: View {
    let recipe: Recipe

    var body: some View {
        let size = Mixer.size(recipe)
        VectorCanvas(size: size, draw: Mixer.compose(recipe))
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .shadow(color: .black.opacity(0.28), radius: 1)
    }
}

/// The invented flag as a large PNG, made only when it is shared.
struct SharedFlag: Transferable {
    let recipe: Recipe

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { f in
            Render.image(size: Mixer.size(f.recipe), width: 2400, draw: Mixer.compose(f.recipe)).pngData() ?? Data()
        }
        .suggestedFileName { "\(Mixer.name($0.recipe)).png" }
    }
}
