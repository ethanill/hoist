import SwiftUI

/// True Colours, one flag: pick a colour, tap an area, check your work.
struct ColourSession: View {
    let first: Country
    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var country: Country?

    var body: some View {
        NavigationStack {
            ColourBoard(country: country ?? first, next: next)
                .id(country ?? first)
                .paperPage()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { Passage.turn { dismiss() } } }
                    ToolbarItem(placement: .principal) {
                        GameTitle("True Colours", "\(progress.painted.count) of \(Atlas.shared.countries.count) coloured")
                    }
                }
        }
    }

    private func next() {
        let now = country ?? first
        let left = Atlas.shared.countries.filter { !progress.painted.contains($0.code) && $0 != now }
        country = left.randomElement() ?? Atlas.shared.countries.randomElement()
    }
}

private struct ColourBoard: View {
    let country: Country
    let next: () -> Void

    @Environment(Progress.self) private var progress
    @State private var sheet: PaintSheet
    @State private var palette: [RGB]
    @State private var brush: RGB?
    @State private var paint: [Int: RGB] = [:]
    @State private var wrong: Set<Int> = []
    @State private var checks = 0
    @State private var peeked = false
    @State private var peeking = false
    @State private var solved = false
    @State private var taps = 0
    /// The finished flag takes to the wind for a moment before it settles.
    @State private var flying = false
    @Environment(\.accessibilityReduceMotion) private var still

    init(country: Country, next: @escaping () -> Void) {
        self.country = country
        self.next = next
        let s = PaintSheet(Atlas.shared.drawing(country.code))
        _sheet = State(initialValue: s)
        _palette = State(initialValue: s.palette(seed: UInt64.random(in: 0...999_999)))
    }

    private var complete: Bool { paint.count == sheet.regions.count }

    var body: some View {
        VStack(spacing: 0) {
            Text(country.spokenName)
                .font(.bodoni(44, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 12)
            flag.padding(.horizontal, 20)
            Spacer(minLength: 12)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(solved ? Theme.right : wrong.isEmpty ? Theme.haze : Theme.wrong)
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
                .padding(.horizontal, 24)
                .contentTransition(.opacity)

            if solved {
                Button("Next flag") { Passage.turn(.only(.country(country.code)), to: next) }.buttonStyle(FilledButton()).padding(20)
            } else {
                swatches.padding(.vertical, 12)
                HStack(spacing: 12) {
                    Text("Hold to peek")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Theme.cloud.opacity(peeking ? 0.6 : 1), in: .rect(cornerRadius: 10))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in if !peeking { peeking = true; peeked = true } }
                                .onEnded { _ in peeking = false }
                        )
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction {
                            peeked = true; peeking.toggle()
                        }
                    Button("Check", action: check).buttonStyle(FilledButton()).disabled(!complete)
                }
                .padding(20)
            }
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.25), value: solved)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .sensoryFeedback(trigger: checks) { _, _ in solved ? .success : .error }
    }

    private var message: String {
        if solved {
            return peeked
                ? "Right, but you peeked. Do it from memory to add \(country.spokenName) to your collection."
                : "Spot on! \(country.spokenName) joins your collection."
        }
        if !wrong.isEmpty {
            return wrong.count == 1
                ? "Not quite. One area is wrong, marked with a cross." : "Not quite. \(wrong.count) areas are wrong, marked with crosses."
        }
        if brush == nil { return "Pick a colour, then tap where it goes." }
        let left = sheet.regions.count - paint.count
        return left == 0 ? "All filled in. Think you've got it?" : left == 1 ? "1 area left" : "\(left) areas left"
    }

    private var flag: some View {
        ZStack {
            VectorCanvas(size: sheet.drawing.art.size) { sheet.draw(in: $0, paint: paint) }
                .overlay { crosses }
            FlagCanvas(drawing: sheet.drawing).opacity(solved || peeking ? 1 : 0)
        }
        .opacity(flying ? 0 : 1)
        .animation(.easeInOut(duration: 0.3), value: flying)
        .overlay {
            PaintedFlag(cloth: flying ? .country(country.code) : nil)
                .padding(.horizontal, -20)
                .padding(.vertical, -30)
                .accessibilityHidden(true)
        }
        .aspectRatio(sheet.drawing.art.aspect, contentMode: .fit)
        .overlay {
            GeometryReader { geo in
                Color.clear.contentShape(.rect).onTapGesture { p in
                    guard !solved, let brush else { return }
                    let k = sheet.drawing.art.width / geo.size.width
                    if let r = sheet.region(at: CGPoint(x: p.x * k, y: p.y * k), slop: 9 * k) {
                        paint[r] = brush
                        wrong.remove(r)
                        taps += 1
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            solved
                ? "Finished flag of \(country.spokenName)"
                : "Uncoloured flag of \(country.spokenName), \(paint.count) of \(sheet.regions.count) areas coloured"
        )
        .accessibilityActions {
            if let brush {
                ForEach(sheet.regions.indices, id: \.self) { i in
                    Button("Colour area \(i + 1) \(brush.name)") {
                        paint[i] = brush; wrong.remove(i)
                    }
                }
            }
        }
    }

    private var crosses: some View {
        Canvas { ctx, size in
            let k = size.width / sheet.drawing.art.width
            for r in wrong {
                let p = sheet.anchor(r)
                let c = CGPoint(x: p.x * k, y: p.y * k)
                var x = Path()
                x.move(to: CGPoint(x: c.x - 8, y: c.y - 8)); x.addLine(to: CGPoint(x: c.x + 8, y: c.y + 8))
                x.move(to: CGPoint(x: c.x + 8, y: c.y - 8)); x.addLine(to: CGPoint(x: c.x - 8, y: c.y + 8))
                ctx.stroke(x, with: .color(.white), style: .init(lineWidth: 7, lineCap: .round))
                ctx.stroke(x, with: .color(Color(red: 0.72, green: 0.1, blue: 0.1)), style: .init(lineWidth: 3.5, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
    }

    private var swatches: some View {
        HStack(spacing: 10) {
            ForEach(palette, id: \.self) { c in
                Button {
                    brush = c
                } label: {
                    Circle()
                        .fill(Color(c))
                        .strokeBorder(Theme.haze.opacity(0.6), lineWidth: 1)
                        .frame(minWidth: 30, maxWidth: 48)
                        .shadow(color: .black.opacity(0.3), radius: 1)
                        .padding(4)
                        .overlay { if brush == c { Circle().strokeBorder(Theme.ink, lineWidth: 3) } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(brush == c ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
    }

    private func check() {
        let bad = Set(sheet.regions.indices.filter { paint[$0] != sheet.regions[$0].color })
        wrong = bad
        if bad.isEmpty {
            solved = true
            if !still {
                flying = true
                Task {
                    try? await Task.sleep(for: .seconds(2.2)); flying = false
                }
            }
            if !peeked { progress.markPainted(country.code) }
        }
        checks += 1
    }
}
