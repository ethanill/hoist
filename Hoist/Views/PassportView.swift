import SwiftUI

/// A spread of two pages with a stamp for each thing achieved in the games.
struct PassportView: View {
    /// Shown on top of another page, and so in need of a way to close it.
    var onTop = false
    /// Goes back to the page it was opened from.
    let close: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.horizontalSizeClass) private var width
    @State private var chosen: String?
    /// The stamps that are seen now for the first time, and those of them that have come down.
    @State private var fresh: [String] = []
    @State private var landed: Set<String> = []
    // How far the passport still has to open: 1 is shut. The cover turns first, and then the page behind it.
    @State private var cover = 1.0
    @State private var page = 1.0
    @State private var aside = 1.0
    /// Which side of the turn is on show. Set without animation, or it would fade.
    @State private var shut = true
    @State private var begun = false
    /// The arrow at the fold waits until the passport is open.
    @State private var opened = false
    /// The page in view, where there is only room for one.
    @State private var at = 0

    /// Both pages as large as they go. A phone has room for one at a time, and the edge of the other past the fold.
    private struct Plan {
        static let rim = 5.0, edge = 12.0, peek = 26.0
        let one: Bool, low: Bool
        let u: CGFloat, room: CGSize

        init(_ room: CGSize) {
            self.room = room
            one = room.width < 640 && room.height > room.width
            func size(_ high: Double) -> CGFloat { min((room.width - 32) / (2 * Stamp.pageWidth + 2 * Self.rim), (room.height - 20) / (high + 2 * Self.rim), 1.9) }
            low = !one && size(Stamp.lowHeight) > size(Stamp.tallHeight) * Stamp.tallScale * 1.25
            let across = min(room.width - Self.edge - Self.peek, 460) / (Stamp.pageWidth + Self.rim)
            u = max(0.1, one ? min(across, (room.height - 20) / (Stamp.tallHeight + 2 * Self.rim)) : size(low ? Stamp.lowHeight : Stamp.tallHeight))
        }

        var high: Double { low ? Stamp.lowHeight : Stamp.tallHeight }
        /// One page with its edge of the cover.
        var leaf: CGSize { CGSize(width: (Stamp.pageWidth + Self.rim) * u, height: (high + 2 * Self.rim) * u) }

        /// How far to move the passport for it to lie in the middle when shut. Its cover is on the page to the right of the fold.
        func shut(at page: Int) -> CGFloat {
            guard one else { return -leaf.width / 2 }
            return (room.width - leaf.width) / 2 - (page == 0 ? Self.edge + leaf.width : room.width - Self.edge - leaf.width)
        }
    }

    /// It opens at the page with the new stamps.
    private var first: Int {
        let new = begun ? fresh : progress.freshStamps
        return !new.isEmpty && new.allSatisfy { Stamp.find($0)?.page == 1 } ? 1 : 0
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { room in
                let plan = Plan(room.size)
                ScrollViewReader { reader in
                    ScrollView(plan.one ? .horizontal : .vertical) {
                        book(plan, reader)
                            .padding(.horizontal, plan.one ? Plan.edge : 0)
                            .padding(.vertical, 10)
                            .frame(minWidth: room.size.width, minHeight: room.size.height)
                            .id("book")
                            .onGeometryChange(for: Int.self) { $0.frame(in: .scrollView).minX < (room.size.width - $0.size.width) / 2 - 1 ? 1 : 0 } action: { at = $0 }
                    }
                    .defaultScrollAnchor(!plan.one ? .top : first == 1 ? .trailing : .leading)
                    .scrollTargetBehavior(PageTurn())
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: chosen) { if plan.one, let p = chosen.flatMap(Stamp.find)?.page { turn(to: p, reader) } }
                }
            }
            .task {
                guard !begun else { return }
                await open()
            }
            slip
        }
        .paperPage()
        .navigationTitle("Passport")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { PageTitle("Passport") }
            if onTop { ToolbarItem(placement: .cancellationAction) { Button("Done") { Passage.turn(to: close) } } }
        }
        .background { if !onTop { BackButton { Passage.turn(keepsTabs: true, to: close) } } }
        .sensoryFeedback(.impact(weight: .heavy), trigger: landed.count)
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func book(_ plan: Plan, _ reader: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            leaf(0, plan)
                .rotation3DEffect(.degrees(89.9 * page), axis: (0, 1, 0), anchor: .trailing, perspective: plan.one ? 0.2 : 0.35)
                .opacity(shut ? 0 : 1)
            leaf(1, plan)
                .overlay {
                    if shut {
                        PassportCover(unit: plan.u, type: plan.low ? plan.u * 0.66 : nil)
                            .clipShape(outline(1, plan, radius: 12))
                            .rotation3DEffect(.degrees(-89.9 * (1 - cover)), axis: (0, 1, 0), anchor: .leading, perspective: plan.one ? 0.2 : 0.35)
                    }
                }
        }
        .offset(x: aside * plan.shut(at: first))
        .overlay(alignment: .topLeading) {
            if plan.one {
                Button { turn(to: 1 - at, reader) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.paper)
                        .rotationEffect(.degrees(at == 1 ? 180 : 0))
                        .frame(width: 32, height: 32)
                        .background(Theme.ink, in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Turn to \(Stamp.pages[1 - at])")
                .opacity(opened ? 1 : 0)
                .position(x: plan.leaf.width, y: 256 * plan.u)
            }
        }
    }

    /// Turns to a page, where only one fits.
    private func turn(to page: Int, _ reader: ScrollViewProxy) {
        guard page != at else { return }
        withAnimation(still ? nil : .easeInOut(duration: 0.4)) { reader.scrollTo("book", anchor: page == 0 ? .leading : .trailing) }
    }

    /// The corners are round on the outside only.
    private func outline(_ p: Int, _ plan: Plan, radius: CGFloat) -> UnevenRoundedRectangle {
        let r = radius * plan.u
        return .init(topLeadingRadius: p == 0 ? r : 0, bottomLeadingRadius: p == 0 ? r : 0, bottomTrailingRadius: p == 0 ? 0 : r, topTrailingRadius: p == 0 ? 0 : r)
    }

    private func leaf(_ p: Int, _ plan: Plan) -> some View {
        let u = plan.u, k = plan.low ? 1 : Stamp.tallScale, rim = Plan.rim * u
        let fold: (UnitPoint, UnitPoint) = p == 0 ? (.trailing, .leading) : (.leading, .trailing)
        return ZStack {
            Theme.leaf
            PagePrint()
            Text(Stamp.pages[p])
                .font(.custom("BodoniSvtyTwoITCTT-Book", fixedSize: 17 * u))
                .foregroundStyle(Theme.haze)
                .accessibilityAddTraits(.isHeader)
                .position(x: Stamp.pageWidth / 2 * u, y: 20 * u)
            ForEach(Stamp.all.filter { $0.page == p }) { s in
                let at = plan.low ? s.low : s.tall
                place(s)
                    .frame(width: s.width * s.fit * k * u, height: s.height * s.fit * k * u)
                    .rotationEffect(.degrees(at.turn))
                    .position(x: at.x * u, y: at.y * u)
            }
        }
        .frame(width: Stamp.pageWidth * u, height: plan.high * u)
        .overlay {
            // The pages dip towards the fold.
            LinearGradient(stops: [.init(color: .black.opacity(0.16), location: 0), .init(color: .black.opacity(0.04), location: 0.05), .init(color: .clear, location: 0.12)], startPoint: fold.0, endPoint: fold.1)
                .allowsHitTesting(false)
        }
        .clipShape(outline(p, plan, radius: 8))
        .padding(p == 0 ? .leading : .trailing, rim)
        .padding(.vertical, rim)
        .background { outline(p, plan, radius: 12).fill(Theme.cover).shadow(color: .black.opacity(0.16), radius: 7, y: 3) }
        .accessibilityElement(children: .contain)
    }

    private func place(_ s: Stamp) -> some View {
        let got = progress.stamps[s.id] != nil, waiting = fresh.contains(s.id) && !landed.contains(s.id), on = chosen == s.id
        return Button { withAnimation(.easeOut(duration: 0.16)) { chosen = on ? nil : s.id } } label: {
            StampPicture(stamp: s).opacity(got || on ? 1 : 0.62).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .scaleEffect(waiting ? 1.9 : on ? 1.07 : 1)
        .opacity(waiting ? 0 : 1)
        .accessibilityLabel("\(s.title), \(got ? "stamped" : "not stamped yet")")
        .accessibilityHint(story(s))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// What to do for a stamp, and how that is going.
    private func story(_ s: Stamp) -> String {
        let date = progress.stamps[s.id], best = date == nil ? nil : Difficulty.allCases.first { $0.stamp == s.id }.flatMap { progress.best($0) }
        let state = date.map { d in Stamp.day(d).map { "Stamped on \($0)." } ?? "You earned this before the stamp existed." }
        return [s.task, best.map { "Your best time is \($0.total.clock)." }, state ?? Stamp.soFar(s.id, progress.done)].compactMap { $0 }.joined(separator: " ")
    }

    private var slip: some View {
        let s = chosen.flatMap(Stamp.find), got = progress.stamps.count, wide = width == .regular, fresh = begun ? fresh : progress.freshStamps
        let title = s?.title ?? (!fresh.isEmpty ? Stamp.heading(fresh) : "\(got) of \(Stamp.all.count) stamps")
        let text = s.map(story) ?? (!fresh.isEmpty ? fresh.compactMap { Stamp.find($0)?.title }.joined(separator: ", ") + "." : got == Stamp.all.count ? "Passport full. You've earned every stamp." : "Every outline is a stamp waiting to be earned. Tap one to see how.")
        return VStack(alignment: wide ? .center : .leading, spacing: 3) {
            Text(title).font(.bodoni(25, relativeTo: .title2)).foregroundStyle(Theme.ink)
            Text(text).font(.subheadline).foregroundStyle(Theme.haze).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(wide ? .center : .leading)
        .frame(maxWidth: 700, minHeight: wide ? 74 : 92, alignment: wide ? .top : .topLeading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .overlay(alignment: .top) { if !wide { Theme.line.frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }

    /// The cover swings open like that of a book, and new stamps come down one after another.
    private func open() async {
        fresh = progress.freshStamps
        begun = true
        progress.sawPassport()
        guard !still else {
            (cover, page, aside, shut, opened, landed) = (0, 0, 0, false, true, Set(fresh))
            return
        }
        try? await Task.sleep(for: .seconds(0.45))
        withAnimation(.timingCurve(0.5, 0, 0.9, 0.6, duration: 0.42)) { cover = 0 }
        // The view follows once the cover is well on its way.
        withAnimation(.timingCurve(0.45, 0, 0.2, 1, duration: 0.66).delay(0.24)) { aside = 0 }
        try? await Task.sleep(for: .seconds(0.42))
        shut = false
        withAnimation(.timingCurve(0.2, 0.6, 0.3, 1, duration: 0.46)) { page = 0 }
        try? await Task.sleep(for: .seconds(0.5))
        withAnimation(.easeOut(duration: 0.25)) { opened = true }
        // The top prize comes down last.
        for id in fresh.filter({ $0 != "prize" }) + fresh.filter({ $0 == "prize" }) {
            withAnimation(.timingCurve(0.5, 0, 0.9, 0.5, duration: 0.17)) { _ = landed.insert(id) }
            try? await Task.sleep(for: .seconds(0.2))
        }
    }
}

/// Gives the back button of a page something else to do. Swiping back from the edge is left as it is.
private struct BackButton: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Hook { Hook() }
    func updateUIViewController(_ hook: Hook, context: Context) { hook.action = action }

    final class Hook: UIViewController {
        var action: () -> Void = {}

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            var page: UIViewController = self
            while let up = page.parent, !(up is UINavigationController) { page = up }
            page.navigationItem.backAction = UIAction { [weak self] _ in self?.action() }
        }
    }
}

/// Comes to rest at one page or the other, never between them.
private struct PageTurn: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard context.axes.contains(.horizontal) else { return }
        let far = max(0, context.contentSize.width - context.containerSize.width)
        target.rect.origin.x = target.rect.origin.x > far / 2 ? far : 0
    }
}

/// Tells the reader about new stamps.
struct StampNotice: View {
    let ids: [String]

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(ids.prefix(3).compactMap(Stamp.find)) { StampPicture(stamp: $0).frame(height: ids.count > 2 ? 44 : 50) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(Stamp.heading(ids)).font(.headline)
                Text(ids.compactMap { Stamp.find($0)?.title }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Theme.haze)
            }
            .multilineTextAlignment(.leading)
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 10)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .background(Theme.cloud, in: .rect(cornerRadius: 14))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your passport")
    }
}

/// Shows new stamps at the top of a page for a moment, as they are earned. Touching them opens the passport over the page.
private struct StampNews: ViewModifier {
    @Environment(Progress.self) private var progress
    @State private var showing: [String] = []
    @State private var passport = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if !showing.isEmpty {
                    Button { showing = []; passport = true } label: { StampNotice(ids: showing) }
                        .buttonStyle(.plain)
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
                        .padding(.horizontal, 12)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onChange(of: progress.news) { _, new in
                guard !new.isEmpty else { return }
                withAnimation(.easeOut(duration: 0.26)) { showing = new }
                progress.sawNews()
                AccessibilityNotification.Announcement("New stamp: \(new.compactMap { Stamp.find($0)?.title }.joined(separator: ", "))").post()
            }
            .task(id: showing) {
                guard !showing.isEmpty else { return }
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { withAnimation(.easeIn(duration: 0.26)) { showing = [] } }
            }
            .fullScreenCover(isPresented: $passport) { NavigationStack { PassportView(onTop: true) { passport = false } } }
    }
}

extension View {
    /// For a page where stamps can be earned.
    func tellsOfStamps() -> some View { modifier(StampNews()) }
}
