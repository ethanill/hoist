import SwiftUI

/// A small book with a stamp for each thing achieved in the games.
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
    /// The arrows wait until the passport is open.
    @State private var opened = false
    /// Counts the stamps as they come down, for a thump each.
    @State private var thumps = 0
    /// The page in view. Where there is room for two, the one on the left.
    @State private var at = 0
    /// Where the book is open, in pages: 1.5 is halfway through turning over from the second page to the third.
    @State private var place = 0.0

    /// Both pages as large as they go. A phone has room for one at a time, and the edge of the other past the fold.
    fileprivate struct Plan {
        static let rim = 5.0, edge: CGFloat = 12, peek: CGFloat = 26
        /// How far past the pages the middle of an arrow may be.
        static let out: CGFloat = 28
        let one: Bool, low: Bool
        let u: CGFloat, room: CGSize

        init(_ room: CGSize) {
            self.room = room
            one = room.width < 640 && room.height > room.width
            func size(_ high: Double) -> CGFloat {
                min((room.width - 48) / (2 * Stamp.pageWidth + 2 * Self.rim), (room.height - 20) / (high + 2 * Self.rim), 1.9)
            }
            low = !one && size(Stamp.lowHeight) > size(Stamp.tallHeight) * Stamp.tallScale * 1.25
            let across = min(room.width - Self.edge - Self.peek, 460) / (Stamp.pageWidth + Self.rim)
            u = max(
                0.1,
                one ? min(across, (room.height - 20) / (Stamp.tallHeight + 2 * Self.rim)) : size(low ? Stamp.lowHeight : Stamp.tallHeight))
        }

        var high: Double { low ? Stamp.lowHeight : Stamp.tallHeight }
        /// One page with its edge of the cover.
        var leaf: CGSize { CGSize(width: (Stamp.pageWidth + Self.rim) * u, height: (high + 2 * Self.rim) * u) }

        /// How many pages are turned at once.
        var step: Int { one ? 1 : 2 }
        /// On a phone, from where the left page is in view to where the right one is.
        var across: CGFloat { max(1, 2 * leaf.width + 2 * Self.edge - room.width) }

        /// Where the left edge of the passport is.
        func left(at place: Double) -> CGFloat { one ? Self.edge - across * CGFloat(Fold.across(place)) : room.width / 2 - leaf.width }

        /// How far to move the passport for it to lie in the middle when shut. Its cover is on the page to the right of the fold.
        func shut(at page: Int) -> CGFloat { (room.width - leaf.width) / 2 - left(at: Double(page)) - leaf.width }

        /// The arrows are beside the pages, or on their edges where there is no room for that. On a phone they are at the fold and at the
        /// edge of the screen.
        func arrow(_ way: Int, at page: Int) -> CGPoint {
            let folded = one && (page % 2 == 0) == (way > 0),
                half = folded ? min(room.width / 2 - 22, Self.edge + leaf.width - room.width / 2) : one ? room.width / 2 - 22 : leaf.width
            let out = one ? 0 : min(Self.out, room.width / 2 - leaf.width - 22)
            let down: CGFloat = low ? leaf.height / 2 : CGFloat(256 + Self.rim) * u, top = (room.height - leaf.height) / 2
            return CGPoint(x: room.width / 2 + CGFloat(way) * (half + out), y: top + down)
        }
    }

    /// It opens at the first page with a new stamp.
    private var first: Int { (begun ? fresh : progress.freshStamps).compactMap { Stamp.find($0)?.page }.min() ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { room in
                let plan = Plan(room.size)
                ZStack(alignment: .topLeading) {
                    book(plan)
                    if opened {
                        arrow(-1, plan)
                        arrow(1, plan)
                    }
                }
                .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                .contentShape(.rect)
                .highPriorityGesture(drag(plan))
                .onAppear { rest(at: first, plan) }
                .onChange(of: plan.one) { rest(at: at, plan) }
                .onChange(of: chosen) { if plan.one, let p = chosen.flatMap(Stamp.find)?.page { turn(to: p, plan) } }
            }
            // A page rises as it turns, and passes over what is below the book.
            .zIndex(1)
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
        .sensoryFeedback(.impact(weight: .heavy), trigger: thumps)
        .sensoryFeedback(.impact(weight: .light), trigger: at) { _, _ in opened }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func book(_ plan: Plan) -> some View {
        HStack(spacing: 0) {
            side(0, plan)
                .rotation3DEffect(.degrees(89.9 * page), axis: (0, 1, 0), anchor: .trailing, perspective: plan.one ? 0.2 : 0.35)
                .opacity(shut ? 0 : 1)
            side(1, plan)
                .overlay {
                    if shut {
                        PassportCover(unit: plan.u, type: plan.low ? plan.u * 0.66 : nil)
                            .clipShape(outline(1, plan, radius: 12))
                            .rotation3DEffect(
                                .degrees(-89.9 * (1 - cover)), axis: (0, 1, 0), anchor: .leading, perspective: plan.one ? 0.2 : 0.35)
                    }
                }
        }
        .fixedSize()
        .modifier(Across(place: place, plan: plan))
        .offset(x: aside * plan.shut(at: plan.one ? first : first - first % 2), y: (plan.room.height - plan.leaf.height) / 2)
    }

    @ViewBuilder private func arrow(_ way: Int, _ plan: Plan) -> some View {
        let to = at + way * plan.step
        if Stamp.pages.indices.contains(to) {
            Button {
                turn(to: to, plan)
            } label: {
                Image(systemName: way < 0 ? "chevron.left" : "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 32, height: 32)
                    .background(Theme.ink, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Turn \(way < 0 ? "back " : "")to \(Stamp.pages[to])")
            .position(plan.arrow(way, at: at))
            .transition(.opacity)
        }
    }

    // MARK: Turning the pages

    /// The pages follow the finger, and come to rest at the next one or where they were.
    private func drag(_ plan: Plan) -> some Gesture {
        let far = plan.one ? plan.across : plan.leaf.width, last = Double(Stamp.pages.count - plan.step)
        return DragGesture(minimumDistance: 12)
            .onChanged { d in
                guard opened, !still, abs(d.translation.width) > abs(d.translation.height) || place != Double(at) else { return }
                let step = Double(plan.step), moved = Double(-d.translation.width / far), by = min(step, max(-step, moved))
                place = min(last, max(0, Double(at) + by))
            }
            .onEnded { d in
                guard opened, abs(d.predictedEndTranslation.width) > abs(d.predictedEndTranslation.height) || place != Double(at) else {
                    return
                }
                let by = d.predictedEndTranslation.width
                turn(to: at + (abs(by) > far * 0.45 ? (by < 0 ? plan.step : -plan.step) : 0), plan)
            }
    }

    private func turn(to page: Int, _ plan: Plan) {
        let to = min(Stamp.pages.count - plan.step, max(0, plan.one ? page : page - page % 2)), left = Double(to) - place
        // What is said below is about a stamp that is in view.
        if to / 2 != at / 2, let c = chosen.flatMap(Stamp.find), c.page / 2 != to / 2 { chosen = nil }
        withAnimation(still ? nil : .easeOut(duration: 0.2)) { at = to }
        guard left != 0 else { return }
        // The rest of a turn that a finger began takes less time than a whole one.
        withAnimation(still ? nil : .timingCurve(0.35, 0, 0.25, 1, duration: 0.3 + 0.36 * min(1, abs(left) / Double(plan.step)))) {
            place = Double(to)
        }
    }

    /// Puts it at a page without turning.
    private func rest(at page: Int, _ plan: Plan) {
        at = plan.one ? page : page - page % 2
        place = Double(at)
    }

    /// The corners are round on the outside only.
    private func outline(_ p: Int, _ plan: Plan, radius: CGFloat) -> UnevenRoundedRectangle {
        let r = radius * plan.u
        return .init(
            topLeadingRadius: p == 0 ? r : 0, bottomLeadingRadius: p == 0 ? r : 0, bottomTrailingRadius: p == 0 ? 0 : r,
            topTrailingRadius: p == 0 ? 0 : r)
    }

    /// All the pages on one side of the fold, on top of each other, and the edge of the cover round them.
    private func side(_ side: Int, _ plan: Plan) -> some View {
        ZStack {
            ForEach(Array(stride(from: side, to: Stamp.pages.count, by: 2)), id: \.self) { p in
                leaf(p, plan)
                    .modifier(Turning(place: place, page: p, one: plan.one))
                    // On the left the last page is on top, and on the right the first.
                    .zIndex(side == 0 ? Double(p) : -Double(p))
            }
        }
        .padding(side == 0 ? .leading : .trailing, Plan.rim * plan.u)
        .padding(.vertical, Plan.rim * plan.u)
        .background { outline(side, plan, radius: 12).fill(Theme.cover).shadow(color: .black.opacity(0.16), radius: 7, y: 3) }
    }

    private func leaf(_ p: Int, _ plan: Plan) -> some View {
        let u = plan.u, k = plan.low ? 1 : Stamp.tallScale
        let fold: (UnitPoint, UnitPoint) = p % 2 == 0 ? (.trailing, .leading) : (.leading, .trailing)
        return ZStack {
            Theme.leaf
            PagePrint()
            Text(Stamp.pages[p])
                .font(.bodoni(fixed: 17 * u))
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
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.16), location: 0), .init(color: .black.opacity(0.04), location: 0.05),
                    .init(color: .clear, location: 0.12)
                ], startPoint: fold.0, endPoint: fold.1
            )
            .allowsHitTesting(false)
        }
        .clipShape(outline(p % 2, plan, radius: 8))
        .accessibilityElement(children: .contain)
    }

    private func place(_ s: Stamp) -> some View {
        let got = progress.stamps[s.id] != nil, waiting = fresh.contains(s.id) && !landed.contains(s.id), on = chosen == s.id
        return Button {
            // A page that is being turned away from can still be touched until it is covered.
            guard s.page / 2 == at / 2 else { return }
            withAnimation(.easeOut(duration: 0.16)) { chosen = on ? nil : s.id }
        } label: {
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
        let date = progress.stamps[s.id], best = date == nil ? nil : progress.best(s)
        let state = date.map { d in Stamp.day(d).map { "Stamped on \($0)." } ?? "You earned this before the stamp existed." }
        return [s.task, best.map { "Your best time is \($0.total.clock)." }, state ?? Stamp.soFar(s.id, progress.done)].compactMap { $0 }
            .joined(separator: " ")
    }

    private var slip: some View {
        let s = chosen.flatMap(Stamp.find), got = progress.stamps.count, wide = width == .regular,
            fresh = begun ? fresh : progress.freshStamps
        let title = s?.title ?? (!fresh.isEmpty ? Stamp.heading(fresh) : "\(got) of \(Stamp.all.count) stamps")
        let text =
            s.map(story)
            ?? (!fresh.isEmpty
                ? fresh.compactMap { Stamp.find($0)?.title }.joined(separator: ", ") + "."
                : got == Stamp.all.count
                    ? "Passport full. You've earned every stamp." : "Every outline is a stamp waiting to be earned. Tap one to see how.")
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
        // Only those in view are seen to come down.
        landed = Set(fresh.filter { Stamp.find($0).map { $0.page / 2 } != first / 2 })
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
        for id in fresh.filter({ $0 != Stamp.prize }) + fresh.filter({ $0 == Stamp.prize }) where !landed.contains(id) {
            withAnimation(.timingCurve(0.5, 0, 0.9, 0.5, duration: 0.17)) { _ = landed.insert(id) }
            thumps += 1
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

/// How the pages lie when the book is open at a place, which is counted in pages. A page turns about the fold: first its front
/// lifts, and then its back comes down on the other side.
enum Fold {
    /// On a phone, the first half of the way from one pair of pages to the next goes across to the other page, and only the second half
    /// turns it.
    static func across(_ place: Double) -> Double {
        let r = place - 2 * (place / 2).rounded(.down)
        return r > 1 ? 2 - r : r
    }

    /// How far a page is turned from lying flat, or nil if it cannot be seen.
    static func angle(of page: Int, at place: Double, one: Bool) -> Double? {
        let s = Int((place / 2).rounded(.down)), r = place - 2 * Double(s), turned = one ? max(0, r - 1) : r / 2, left = page % 2 == 0
        if page / 2 == s { return left ? 0 : turned < 0.5 ? -180 * turned : nil }
        if page / 2 == s + 1, turned > 0 { return left ? (turned > 0.5 ? 180 * (1 - turned) : nil) : 0 }
        return nil
    }
}

private struct Turning: ViewModifier, Animatable {
    var place: Double
    let page: Int, one: Bool

    var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    func body(content: Content) -> some View {
        let angle = Fold.angle(of: page, at: place, one: one)
        content
            // The loose edge of a page stands out from the one behind it.
            .background { Theme.leaf.shadow(color: .black.opacity((angle ?? 0) == 0 ? 0 : 0.26), radius: 7) }
            .rotation3DEffect(
                .degrees(angle ?? 0), axis: (0, 1, 0), anchor: page % 2 == 0 ? .trailing : .leading, perspective: one ? 0.2 : 0.35
            )
            .opacity(angle == nil ? 0 : 1)
            .allowsHitTesting(angle == 0)
            .accessibilityHidden(angle == nil)
    }
}

/// Keeps the page that is being read in view, where there is only room for one.
private struct Across: ViewModifier, Animatable {
    var place: Double
    let plan: PassportView.Plan

    var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    func body(content: Content) -> some View { content.offset(x: plan.left(at: place)) }
}

/// Tells the reader about new stamps.
struct StampNotice: View {
    let ids: [String]
    /// The name of a map that was finished without a mistake. Its ribbon goes across the foot of the stamps, or is there by itself when
    /// there are none.
    var flawless: String?

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(ids.prefix(3).compactMap(Stamp.find)) { StampPicture(stamp: $0).frame(height: ids.count > 2 ? 44 : 50) }
            }
            .padding(.bottom, flawless == nil ? 0 : 19)
            .frame(minWidth: flawless == nil ? nil : 92, minHeight: flawless == nil ? nil : 27)
            .overlay(alignment: .bottom) {
                // It has the room of a whole patch round it.
                if flawless != nil {
                    Image(uiImage: Patch.ribbon).resizable().frame(width: 96, height: 96).offset(y: 9).allowsHitTesting(false)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                Text(ids.isEmpty ? flawless ?? "" : ids.compactMap { Stamp.find($0)?.title }.joined(separator: ", ")).font(.subheadline)
                    .foregroundStyle(Theme.haze)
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
        .accessibilityHint(ids.isEmpty ? "" : "Opens your passport")
    }

    private var title: String { ids.isEmpty ? "Flawless run" : Stamp.heading(ids) + (flawless == nil ? "" : ", flawless run") }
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
                    Button {
                        showing = []; passport = true
                    } label: {
                        StampNotice(ids: showing)
                    }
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
                AccessibilityNotification.Announcement("New stamp: \(new.compactMap { Stamp.find($0)?.title }.joined(separator: ", "))")
                    .post()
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
