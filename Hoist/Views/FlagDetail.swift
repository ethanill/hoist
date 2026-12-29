import SwiftUI

/// A page that a flag leads to.
enum FlagStep: Hashable {
    case globe, flag(Country)
    /// The globe, with this country's flag going up.
    case place(Country)
}

/// A flag's own page, or the globe as asked for from there. They lead on to each other without end, so each takes the place
/// of the last one in the path. One step back then always leads out of them, to the index or wherever they were opened from.
/// It has to be done through the path, as a page opened any other way would still slide in underneath the brush.
struct FlagStepPage: View {
    let step: FlagStep
    @Binding var path: [FlagStep]
    /// In a sheet that begins with a flag, the one on the page under all the others.
    var first: Binding<Country?> = .constant(nil)
    /// Flies the globe back, where the page underneath has a place for it.
    var home: ((GlobeHand) -> Void)?

    var body: some View {
        switch step {
        case .flag(let c):
            FlagDetail(country: c) { c in
                Passage.turn(.pageOwn, keepsTabs: true) {
                    if path.isEmpty { first.wrappedValue = c }
                    path = [.place(c)]
                }
            }
        case .place(let c):
            CountryGlobe(
                country: c,
                open: { c in
                    Passage.turn(.pageOwn, keepsTabs: true) { path = c == first.wrappedValue ? [] : [.flag(c)] }
                }
            ) { hand in
                if let home, hand.rise == nil { home(hand) } else { path.removeAll() }
            }
        case .globe: EmptyView()  // the index has its own
        }
    }
}

/// A flag's page by itself, for a sheet.
struct FlagSheet: View {
    let country: Country
    @State private var path: [FlagStep] = []
    @State private var first: Country?

    var body: some View {
        NavigationStack(path: $path) {
            FlagStepPage(step: .flag(country), path: $path, first: $first)
                .navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $path, first: $first) }
        }
    }
}

private struct CountryGlobe: View {
    let open: (Country) -> Void
    let leave: (GlobeHand) -> Void
    @State private var hand: GlobeHand

    init(country: Country, open: @escaping (Country) -> Void, leave: @escaping (GlobeHand) -> Void) {
        (self.open, self.leave) = (open, leave)
        let hand = GlobeHand()
        if let man = GlobePlace.all.firstIndex(where: { $0.code == country.code }) {
            hand.raise(man, quick: UIAccessibility.isVoiceOverRunning)
        }
        _hand = State(initialValue: hand)
    }

    var body: some View {
        GlobeView(hand: hand, open: open) { leave(hand) }
            // Pulling down turns the world, even on a page that a pull would put away.
            .interactiveDismissDisabled()
    }
}

struct FlagDetail: View {
    @State var country: Country
    let globe: (Country) -> Void
    @State private var part: Country.Part?
    @State private var zooming = false

    private var drawing: FlagDrawing { Atlas.shared.drawing(country.code) }

    /// The painting begins large and low, then settles into its place at the head of the page.
    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    PaintedFlag(cloth: .country(country.code))
                        .frame(height: 210)
                        .scaleEffect(arrived || still ? 1 : 1.3, anchor: .topLeading)
                        .offset(y: arrived || still ? 0 : 90)
                        .padding(.horizontal, -20)
                        .padding(.top, -14)
                        .accessibilityHidden(true)
                        .id("top")
                        .zIndex(2)
                    Text(country.spokenName)
                        .font(.bodoni(country.spokenName.count > 17 ? 38 : 54, relativeTo: .largeTitle))
                        .lineSpacing(-6)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 8)
                        .accessibilityAddTraits(.isHeader)
                        .modifier(Settling(arrived: arrived || still))
                    Section {
                        VStack(alignment: .leading, spacing: 26) {
                            facts
                            Text(country.history)
                                .font(.body)
                                .lineSpacing(4)
                            parts
                            LookAlikeRow(country: country) { c in
                                select(c); proxy.scrollTo("top", anchor: .top)
                            }
                            Button("See it on the globe") { globe(country) }.buttonStyle(FilledButton())
                        }
                        .padding(.top, 14)
                        .padding(.bottom, 20)
                        .modifier(Settling(arrived: arrived || still))
                    } header: {
                        flag.modifier(Settling(arrived: arrived || still))
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 20)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        step(-1); proxy.scrollTo("top", anchor: .top)
                    } label: {
                        Label("Previous flag", systemImage: "chevron.up")
                    }
                    Button {
                        step(1); proxy.scrollTo("top", anchor: .top)
                    } label: {
                        Label("Next flag", systemImage: "chevron.down")
                    }
                }
            }
        }
        .paperPage()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { withAnimation(.spring(duration: 0.8, bounce: 0.12).delay(0.45)) { arrived = true } }
        .fullScreenCover(isPresented: $zooming) { FlagZoom(country: country) }
        .task { await Globe.shared.readAhead() }
    }

    private var flag: some View {
        Button {
            zooming = true
        } label: {
            MeasuredFlag(ratio: country.ratio, aspect: country.aspect) {
                FlagCanvas(drawing: drawing, highlight: part)
            }
            // Capped at the width its height allows, or the grid spreads out and centres the flag.
            .frame(maxWidth: 210 * country.aspect + 26, maxHeight: 236)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 6)
            .padding(.top, 10)
        }
        .buttonStyle(.plain)
        .background { Theme.paper.padding(.horizontal, -20) }
        .overlay(alignment: .bottom) { PageFade().offset(y: 18).padding(.horizontal, -20) }
        .accessibilityLabel("Flag of \(country.spokenName), \(country.ratio). Opens full screen.")
    }

    private var facts: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 5) {
            fact("Adopted", country.adopted)
            fact("Proportions", country.ratio)
            fact("Capital", country.capital)
            fact("Continent", country.continent)
        }
        .font(.subheadline)
    }

    private func fact(_ k: String, _ v: String) -> some View {
        GridRow {
            Text(k).foregroundStyle(Theme.haze)
            Text(v).fontWeight(.medium)
        }
        .accessibilityElement(children: .combine)
    }

    private var parts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Reading the flag")
                .font(.bodoni(28))
                .accessibilityAddTraits(.isHeader)
            Text("Tap a part to pick it out above.")
                .font(.subheadline)
                .foregroundStyle(Theme.haze)
                .padding(.bottom, 8)
            ForEach(country.parts, id: \.self) { p in
                Button {
                    guard !p.paths.isEmpty else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { part = part == p ? nil : p }
                } label: {
                    PartRow(part: p, code: country.code, selected: part == p)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(part == p ? .isSelected : [])
            }
        }
    }

    private func step(_ n: Int) {
        let all = Atlas.shared.countries
        guard let i = all.firstIndex(of: country) else { return }
        select(all[(i + n + all.count) % all.count])
    }

    private func select(_ c: Country) {
        part = nil
        country = c
    }
}

/// The words come up once the brush has passed.
private struct Settling: ViewModifier {
    let arrived: Bool
    func body(content: Content) -> some View { content.opacity(arrived ? 1 : 0).offset(y: arrived ? 0 : 24) }
}

private struct PartRow: View {
    let part: Country.Part
    let code: String
    let selected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            swatch.frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(part.title).font(.headline)
                Text(part.text).font(.subheadline).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(selected ? Theme.cloud : .clear, in: .rect(cornerRadius: 10))
        .padding(.horizontal, -10)
        .contentShape(.rect)
    }

    @ViewBuilder private var swatch: some View {
        if let colors = part.colors {
            let shades = colors.reduce(into: [RGB]()) { out, c in if !out.contains(where: { $0.distance(to: c) < 0.25 }) { out.append(c) } }
            HStack(spacing: 0) { ForEach(shades, id: \.self) { Color($0) } }
                .clipShape(.rect(cornerRadius: 4))
                .shadow(color: .black.opacity(0.28), radius: 0.6)
        } else if part.paths.isEmpty {
            Image(systemName: "ruler").foregroundStyle(Theme.haze).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            EmblemCrop(code: code)
        }
    }
}

/// Just the emblem, on a square of whatever lies behind it.
struct EmblemCrop: View {
    let code: String

    var body: some View {
        let d = Atlas.shared.drawing(code)
        let box = d.art.emblemBox ?? CGRect(origin: .zero, size: d.art.size)
        let side = max(box.width, box.height) * 1.12
        VectorCanvas(size: CGSize(width: side, height: side)) { ctx in
            ctx.translateBy(x: side / 2 - box.midX, y: side / 2 - box.midY)
            d.draw(in: ctx)
        }
        .clipShape(.rect(cornerRadius: 4))
        .shadow(color: .black.opacity(0.28), radius: 0.6)
    }
}

private struct LookAlikeRow: View {
    let country: Country
    let open: (Country) -> Void

    var body: some View {
        let pairs = LookAlike.involving(country.code)
        if !pairs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Easily confused with")
                    .font(.bodoni(28))
                    .accessibilityAddTraits(.isHeader)
                ForEach(pairs) { pair in
                    let other = Atlas.shared[pair.a == country.code ? pair.b : pair.a]
                    Button {
                        open(other)
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            FlagThumb(code: other.code).frame(width: 72)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(other.spokenName).font(.headline)
                                Text(pair.tell).font(.subheadline).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Full screen, pinch to zoom, rendered from vectors at the size being looked at.
struct FlagZoom: View {
    let country: Country
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZoomScroll(drawing: Atlas.shared.drawing(country.code)).ignoresSafeArea()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).background(.regularMaterial, in: .circle)
            }
            .foregroundStyle(Theme.ink)
            .padding()
            .accessibilityLabel("Close")
        }
        .background(Theme.paper.ignoresSafeArea())
    }
}

private struct ZoomScroll: UIViewRepresentable {
    let drawing: FlagDrawing

    func makeUIView(context: Context) -> ZoomView { ZoomView(drawing) }
    func updateUIView(_ v: ZoomView, context: Context) {}

    final class ZoomView: UIScrollView, UIScrollViewDelegate {
        private let flag = UIImageView()
        private let drawing: FlagDrawing
        private var fitted = CGSize.zero

        init(_ d: FlagDrawing) {
            drawing = d
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 12
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            flag.isAccessibilityElement = true
            flag.accessibilityLabel = "Flag, zoomable"
            addSubview(flag)
            let tap = UITapGestureRecognizer(target: self, action: #selector(toggle(_:)))
            tap.numberOfTapsRequired = 2
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != fitted, bounds.width > 0 {
                fitted = bounds.size
                zoomScale = 1
                let w = min(bounds.width - 24, (bounds.height - 160) * drawing.art.aspect)
                flag.frame = CGRect(x: 0, y: 0, width: w, height: w / drawing.art.aspect)
                contentSize = flag.frame.size
                render(1)
            }
            centre()
        }

        private func centre() {
            flag.center = CGPoint(x: max(contentSize.width, bounds.width) / 2, y: max(contentSize.height, bounds.height) / 2)
        }

        private func render(_ zoom: CGFloat) {
            let px = min(flag.bounds.width * zoom * traitCollection.displayScale, 5000)
            if let have = flag.image?.size.width, have >= px * 0.98 { return }
            let d = drawing
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let img = Render.image(size: d.art.size, width: px) { d.draw(in: $0) }
                DispatchQueue.main.async { self?.flag.image = img }
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { flag }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }
        func scrollViewDidEndZooming(_ s: UIScrollView, with view: UIView?, atScale scale: CGFloat) { render(scale) }

        @objc private func toggle(_ g: UITapGestureRecognizer) {
            if zoomScale > 1.01 {
                setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: flag), s = CGSize(width: bounds.width / 4, height: bounds.height / 4)
                zoom(to: CGRect(x: p.x - s.width / 2, y: p.y - s.height / 2, width: s.width, height: s.height), animated: true)
            }
        }
    }
}
