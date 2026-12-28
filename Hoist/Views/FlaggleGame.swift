import SwiftUI

/// One flag or one name in the columns.
private struct Piece: Hashable {
    let isFlag: Bool, code: String
}

/// The piece under the finger. Only what shows it has to follow every move.
@Observable private final class Carry {
    var piece: Piece?
    var over: Piece?
    var at = CGPoint.zero
}

/// Where every piece is on screen just now. Nothing is redrawn when these change, and they change with every scroll.
private final class Places {
    var frames: [Piece: CGRect] = [:]
}

/// Keeps the layout of the names, which takes some working out, until the space for them changes.
private final class Fitted {
    private var key: AnyHashable?
    private(set) var last: NameBoxes?

    func boxes(_ codes: [String], in room: CGSize, most: CGFloat) -> NameBoxes {
        let now: AnyHashable = [AnyHashable(codes), AnyHashable(room.width), AnyHashable(room.height), AnyHashable(most)]
        if let last, key == now { return last }
        let new = NameBoxes(codes.map { Atlas.shared[$0].spokenName }, in: room, most: most)
        (key, last) = (now, new)
        return new
    }
}

/// Flags down one side, every name on the other. Match them against the clock.
struct FlaggleGame: View {
    let difficulty: Difficulty
    /// Leaves the game for the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var round: FlaggleRound
    @State private var start = max(.now, Passage.clears)
    /// There is no score for a round that too many mistakes ended.
    @State private var result: (score: Score?, best: Bool)?
    /// Stamps that this round earned.
    @State private var stamps: [String] = []
    @State private var passport = false
    @State private var carry = Carry()
    @State private var places = Places()
    @State private var fitted = Fitted()
    /// There are more flags below the bottom of the screen.
    @State private var more = false
    @ScaledMetric(relativeTo: .body) private var largest: CGFloat = 17
    @State private var held: Piece?
    /// Matched flags that have left the column. They stay a moment after the match, with their name on them.
    @State private var gone: Set<String> = []
    @State private var shaking: String?
    @State private var note = ""

    /// The flag being read about after the round. Going back from it returns to the results as they were left.
    @State private var reading: [FlagStep] = []

    @ScaledMetric(relativeTo: .title2) private var tall: CGFloat = 50
    /// No taller than the largest text the game uses.
    private var headerHeight: CGFloat { min(tall, 60) }

    init(difficulty: Difficulty, browse: @escaping () -> Void) {
        self.difficulty = difficulty
        self.browse = browse
        _round = State(initialValue: FlaggleRound(difficulty, from: Atlas.shared.countries))
    }

    var body: some View {
        Group {
            if let result {
                NavigationStack(path: $reading) {
                    FlaggleResult(round: round, score: result.score, isBest: result.best, stamps: stamps, passport: { passport = true }, open: { c in Passage.turn(.pageOwn) { reading.append(.flag(c)) } }, browse: browse, again: restart) { dismiss() }
                        // Set here and not inside, or the sizes the page works out for itself would not keep to it.
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .paperPage()
                        .withoutBar()
                        .navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $reading) }
                        .fullScreenCover(isPresented: $passport) { NavigationStack { PassportView(onTop: true) { passport = false } } }
                }
            } else {
                game.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .background(Theme.paper.ignoresSafeArea())
    }

    private var game: some View {
        GeometryReader { geo in
            let room = CGSize(width: min(geo.size.width, 620), height: geo.size.height - headerHeight)
            let order = FlaggleRound.aToZ(round.flags.map { Atlas.shared[$0] })
            let boxes = fitted.boxes(order, in: room, most: min(largest, 20))
            VStack(spacing: 0) {
                header
                HStack(spacing: 0) {
                    flagColumn(boxes.flags, bottom: geo.size.height, bar: geo.safeAreaInsets.bottom)
                    names(order, boxes)
                }
                .frame(width: room.width)
                .frame(maxWidth: .infinity)
            }
            .background(SidewaysDrag(way: { p in piece(at: p).map { $0.isFlag ? .right : .any } }, handle: handle))
            .overlay(alignment: .topLeading) { Carried(carry: carry, boxes: boxes, order: order) }
            .coordinateSpace(.named("game"))
        }
        .sensoryFeedback(.success, trigger: round.matched.count)
        .sensoryFeedback(.error, trigger: round.mistakes)
        .sensoryFeedback(.impact(weight: .light), trigger: carry.piece) { _, new in new != nil }
    }

    private func flagColumn(_ width: CGFloat, bottom: CGFloat, bar: CGFloat) -> some View {
        let flag = max(0, width - 24)
        return ScrollView {
            VStack(spacing: 14) {
                ForEach(round.flags.filter { !gone.contains($0) }, id: \.self) { code in
                    let p = Piece(isFlag: true, code: code), done = round.matched.contains(code)
                    FlagPiece(code: code, done: done, chosen: held == p || carry.over == p, ready: held?.isFlag == false && !done)
                        .frame(width: flag, height: flag / 1.5)
                        .opacity(carry.piece == p ? 0.3 : 1)
                        .offset(x: shaking == code ? 7 : 0)
                        .animation(shaking == code ? .linear(duration: 0.06).repeatCount(5, autoreverses: true) : .default, value: shaking)
                        .contentShape(.rect)
                        .onTapGesture { tap(p) }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("game")) } action: { places.frames[p] = $0 }
                        .transition(.opacity)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 12)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .named("game")).maxY > bottom + 20 } action: { more = $0 }
        }
        .scrollIndicators(.hidden)
        .frame(width: width)
        .overlay(alignment: .bottom) { MoreBelow(start: start, bar: bar).opacity(more ? 1 : 0).animation(.easeOut(duration: 0.25), value: more) }
    }

    /// Every name at once. One that has been matched leaves its place empty, so that no other moves under a finger.
    private func names(_ order: [String], _ boxes: NameBoxes) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(zip(order, boxes.frames)), id: \.0) { code, box in
                let p = Piece(isFlag: false, code: code), done = round.matched.contains(code)
                NamePiece(code: code, size: boxes.size, chosen: held == p || carry.over == p)
                    .frame(width: box.width, height: box.height)
                    .opacity(done ? 0 : carry.piece == p ? 0.3 : 1)
                    .onTapGesture { tap(p) }
                    .allowsHitTesting(!done)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("game")) } action: { places.frames[p] = $0 }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Atlas.shared[code].spokenName)
                    .accessibilityHint(held?.isFlag == true ? "Gives this name to the selected flag" : "Select, then choose a flag")
                    .accessibilityAddTraits(held == p ? [.isButton, .isSelected] : .isButton)
                    .accessibilityHidden(done)
                    .offset(x: box.minX, y: box.minY)
            }
        }
        .padding(EdgeInsets(top: NameBoxes.edge.top, leading: NameBoxes.edge.left, bottom: NameBoxes.edge.bottom, trailing: NameBoxes.edge.right))
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                .accessibilityLabel("Leave the game")
            VStack(alignment: .leading, spacing: -1) {
                TimelineView(.periodic(from: start, by: 1)) { t in
                    Text(max(0, t.date.timeIntervalSince(start)).clock).font(.title2.weight(.medium))
                }
                Text("\(round.matched.count) of \(round.flags.count)").font(.caption).foregroundStyle(Theme.haze)
                    .accessibilityLabel("\(round.matched.count) of \(round.flags.count) matched")
            }
            .monospacedDigit()
            .fixedSize()
            Text(note)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.wrong)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .center)
            Chances(left: difficulty.limit - round.mistakes, of: difficulty.limit)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .frame(height: headerHeight)
    }

    /// The piece at a point, if it is still to be matched. Pieces scrolled away under the header do not count.
    private func piece(at p: CGPoint) -> Piece? {
        guard p.y >= headerHeight else { return nil }
        let live = round.flags.filter { !round.matched.contains($0) }.map { Piece(isFlag: true, code: $0) } + round.names.map { Piece(isFlag: false, code: $0) }
        let names = fitted.last?.reach ?? 2.5
        return live.first {
            places.frames[$0]?.insetBy(dx: -2.5, dy: $0.isFlag ? -2.5 : -names).contains(p) == true
        }
    }

    private func handle(_ event: SidewaysDrag.Event) {
        switch event {
        case .lift(let p):
            guard let piece = piece(at: p) else { return }
            held = nil
            note = ""
            carry.at = p
            carry.piece = piece
        case .move(let p):
            guard let piece = carry.piece else { return }
            carry.at = p
            let over = self.piece(at: p).flatMap { $0.isFlag == piece.isFlag ? nil : $0 }
            if carry.over != over { carry.over = over }
        case .drop:
            let piece = carry.piece, over = carry.over
            putDown()
            if let piece, let over { match(piece, over) }
        case .tap:
            let piece = carry.piece
            putDown()
            if let piece { tap(piece) }
        case .cancel:
            putDown()
        }
    }

    private func putDown() {
        withAnimation(.easeOut(duration: 0.15)) {
            carry.piece = nil
            carry.over = nil
        }
    }

    private func tap(_ p: Piece) {
        guard !round.matched.contains(p.code) else { return }
        if let held, held.isFlag != p.isFlag { match(held, p) } else { held = held == p ? nil : p }
    }

    private func match(_ a: Piece, _ b: Piece) {
        let flag = a.isFlag ? a.code : b.code, name = a.isFlag ? b.code : a.code
        guard !round.matched.contains(flag), !round.isLost else { return }
        held = nil
        if withAnimation(.easeOut(duration: 0.22), { round.place(name, on: flag) }) {
            note = ""
            guard !round.isOver else { return finish(flag) }
            Task {
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(.easeOut(duration: 0.22)) { _ = gone.insert(flag) }
            }
        } else {
            let left = difficulty.limit - round.mistakes
            note = left == 1 ? "Last chance, the next mistake ends the round." : "Not \(Atlas.shared[name].spokenName)." + (left > 0 ? " +10 seconds" : "")
            shaking = flag
            Task { try? await Task.sleep(for: .milliseconds(350)); shaking = nil }
            if round.isLost { lose() }
        }
    }

    /// No score, and no painting either: that is for a round that was won.
    private func lose() {
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation { result = (nil, false) }
        }
    }

    private func finish(_ last: String) {
        let s = Score(seconds: Date.now.timeIntervalSince(start), mistakes: round.mistakes)
        let best = progress.record(s, difficulty)
        stamps = progress.news
        progress.sawNews()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            Passage.turn(.only(.country(last))) { withAnimation { result = (s, best) } }
        }
    }

    private func restart() {
        Passage.turn {
            round = FlaggleRound(difficulty, from: Atlas.shared.countries)
            gone = []
            stamps = []
            note = ""
            start = max(.now, Passage.clears)
            result = nil
        }
    }
}

private struct FlagPiece: View {
    let code: String
    let done: Bool
    let chosen: Bool
    let ready: Bool

    var body: some View {
        FlagThumb(code: code)
            .opacity(done ? 0.28 : 1)
            .overlay { if chosen { Rectangle().stroke(Theme.ink, lineWidth: 3) } }
            .scaleEffect(chosen ? 1.035 : 1)
            .overlay {
                if done {
                    VStack(spacing: 2) {
                        Image(systemName: "checkmark").font(.headline.weight(.heavy))
                        Text(Atlas.shared[code].spokenName)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(Theme.ink)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(duration: 0.2), value: chosen)
            .animation(.easeOut(duration: 0.25), value: done)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(done ? "\(Atlas.shared[code].spokenName), matched" : FlagWords.describe(code))
            .accessibilityHint(done ? "" : ready ? "Places the selected name here" : "Select, then choose a name")
            .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// How many more mistakes the round will stand. There is a dot for each, and those that are gone turn into crosses.
private struct Chances: View {
    let left: Int
    let of: Int

    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text(left == 0 ? "No chances left" : left == 1 ? "1 chance left" : "\(left) chances left")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(left <= 2 ? Theme.wrong : Theme.ink)
                .monospacedDigit()
            HStack(spacing: dot / 2) {
                ForEach(0..<of, id: \.self) { i in
                    ZStack {
                        if i < left {
                            Circle().fill(Theme.ink).transition(.opacity)
                        } else {
                            Image(systemName: "xmark").font(.system(size: dot * 1.1, weight: .black)).foregroundStyle(Theme.wrong)
                                .transition(.scale(scale: 2.2).combined(with: .opacity))
                        }
                    }
                    .frame(width: dot, height: dot)
                }
            }
            .accessibilityHidden(true)
        }
        .fixedSize()
        .animation(.easeOut(duration: 0.35), value: left)
    }
}

/// A fade and an arrow over the foot of the flags, to show that they go on.
private struct MoreBelow: View {
    let start: Date
    /// The height of the home bar, which the flags run behind.
    let bar: CGFloat

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var nudge = 0

    var body: some View {
        LinearGradient(stops: [.init(color: Theme.paper.opacity(0), location: 0), .init(color: Theme.paper.opacity(0.78), location: 0.55), .init(color: Theme.paper, location: 0.88)], startPoint: .top, endPoint: .bottom)
            .frame(height: 104 + bar)
            .overlay(alignment: .bottom) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 30, height: 30)
                    .background(Theme.ink, in: .circle)
                    .phaseAnimator(Array(0..<8), trigger: nudge) { $0.offset(y: $1.isMultiple(of: 2) ? 0 : 7) } animation: { _ in .easeInOut(duration: 0.4) }
                    .padding(.bottom, 10 + bar)
            }
            .padding(.bottom, -bar)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: start) {
                try? await Task.sleep(for: .seconds(max(0, start.timeIntervalSinceNow) + 0.3))
                if !still, !Task.isCancelled { nudge += 1 }
            }
    }
}

private struct NamePiece: View {
    let code: String
    let size: CGFloat
    var chosen = false

    var body: some View {
        Text(Atlas.shared[code].spokenName)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(chosen ? Theme.paper : Theme.ink)
            .multilineTextAlignment(.leading)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, NameBoxes.pad(size))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(chosen ? Theme.ink : Theme.cloud, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
    }
}

/// What is being dragged. It rides above the finger so that it can be seen. The finger itself does the aiming.
private struct Carried: View {
    let carry: Carry
    let boxes: NameBoxes
    let order: [String]

    var body: some View {
        if let piece = carry.piece {
            Group {
                if piece.isFlag {
                    FlagThumb(code: piece.code).frame(width: 120)
                } else if let i = order.firstIndex(of: piece.code), boxes.frames.indices.contains(i) {
                    NamePiece(code: piece.code, size: boxes.size).frame(width: boxes.frames[i].width, height: boxes.frames[i].height)
                }
            }
            .shadow(color: .black.opacity(0.3), radius: 9, y: 5)
            .position(x: carry.at.x, y: carry.at.y - 46)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The whole round as a marked sheet, in the order the flags were laid out.
private struct FlaggleResult: View {
    let round: FlaggleRound
    /// Missing when too many mistakes ended the round.
    let score: Score?
    let isBest: Bool
    let stamps: [String]
    let passport: () -> Void
    let open: (Country) -> Void
    let browse: () -> Void
    let again: () -> Void
    let done: () -> Void

    @Environment(\.horizontalSizeClass) private var width
    @ScaledMetric(relativeTo: .footnote) private var text: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var narrowest: CGFloat = 95

    var body: some View {
        let sheet = round.sheet, wide = width == .regular
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(score == nil ? "Out of chances" : isBest ? "New best time!" : "All \(round.flags.count) matched!").font(.bodoni(39)).accessibilityAddTraits(.isHeader)
                how.font(.body).padding(.top, 8)
                if sheet.contains(where: { $0.mark != sheet[0].mark }) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { key(sheet) }
                        VStack(alignment: .leading, spacing: 6) { key(sheet) }
                    }
                    .padding(.top, 14)
                }
                if !stamps.isEmpty { Button(action: passport) { StampNotice(ids: stamps) }.buttonStyle(.plain).padding(.top, 18) }
                // Side by side only where the words have room beside the button.
                let onward = wide ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                onward {
                    Text("Pick any flag to learn more about it and improve your skills.").font(.body).frame(maxWidth: .infinity, alignment: .leading)
                    Button { Passage.turn(to: browse) } label: { Label("Browse all flags", systemImage: "flag").padding(.horizontal, 16) }
                        .buttonStyle(QuietButton())
                        .fixedSize(horizontal: wide, vertical: true)
                }
                .padding(.top, 18)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: wide ? narrowest * 1.4 : narrowest), spacing: wide ? 20 : 14, alignment: .top)], spacing: wide ? 26 : 20) {
                    ForEach(sheet, id: \.flag) { m in
                        Button { open(Atlas.shared[m.flag]) } label: { MarkedFlag(marked: m, text: wide ? text + 2 : text) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens its page")
                    }
                }
                .padding(.top, 22)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button("Done", action: done).buttonStyle(QuietButton())
                Button("Play again", action: again).buttonStyle(FilledButton())
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(Theme.paper)
        }
    }

    private var how: Text {
        guard let score else {
            return Text("You matched \(round.matched.count) of \(round.flags.count) before your chances ran out. Go again?")
        }
        let slips = score.mistakes == 0 ? " without a single mistake. Flawless." :
            ". That's \(score.seconds.clock) on the clock, plus \(score.mistakes * 10) seconds for \(score.mistakes == 1 ? "1 mistake" : "\(score.mistakes) mistakes")."
        return Text(score.mistakes == 0 ? "" : "Your time: ") + Text(score.total.clock).bold() + Text(slips + (isBest ? " Your fastest \(round.difficulty.name.lowercased()) round yet." : ""))
    }

    /// What the marks mean, and how many there are of each.
    private func key(_ sheet: [FlaggleRound.Marked]) -> some View {
        ForEach([(FlaggleRound.Mark.right, "first try"), (.mixed, "mixed up"), (.missed, "not reached")], id: \.0) { mark, words in
            let n = sheet.count { $0.mark == mark }
            if n > 0 {
                HStack(spacing: 5) {
                    MarkBadge(mark: mark)
                    Text("\(n) \(words)").font(.system(size: text)).fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct MarkedFlag: View {
    let marked: FlaggleRound.Marked
    let text: CGFloat

    var body: some View {
        let name = Atlas.shared[marked.flag].spokenName, said = marked.said.map { Atlas.shared[$0].spokenName }
        VStack(alignment: .leading, spacing: 2) {
            Color.clear.aspectRatio(3 / 2, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    FlagThumb(code: marked.flag).overlay(alignment: .bottomTrailing) { MarkBadge(mark: marked.mark).padding(2.5).background(Theme.paper, in: .circle).offset(x: 7, y: 7) }
                }
                .padding(.bottom, 7)
            Text(name).fontWeight(.semibold).underline(color: Theme.haze)
            if !said.isEmpty {
                Text("You said")
                ForEach(said, id: \.self) { Text($0).fontWeight(.semibold).foregroundStyle(Theme.wrong) }
            }
        }
        .font(.system(size: text))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name + [.right: ", right first try", .mixed: ", mixed up. You said \(said.formatted())", .missed: ", not reached"][marked.mark]!)
    }
}

private struct MarkBadge: View {
    let mark: FlaggleRound.Mark

    var body: some View {
        Group {
            switch mark {
            case .right: glyph("checkmark", Theme.right)
            case .mixed: glyph("xmark", Theme.wrong)
            case .missed: Circle().strokeBorder(Theme.haze, lineWidth: 2)
            }
        }
        .frame(width: 19, height: 19)
        .accessibilityHidden(true)
    }

    private func glyph(_ name: String, _ color: Color) -> some View {
        Image(systemName: name).font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.paper).frame(width: 19, height: 19).background(color, in: .circle)
    }
}
