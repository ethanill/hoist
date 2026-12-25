import SwiftUI
import UIKit

struct FlaggleGame: View {
    let difficulty: Difficulty

    @Environment(Progress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var round: FlaggleRound
    @State private var start = max(.now, Passage.clears)
    @State private var result: (score: Score, best: Bool)?
    @State private var drag: (code: String, at: CGPoint)?
    @State private var held: String?
    @State private var shaking: String?
    @State private var note = ""
    @State private var boardFrame = CGRect.zero

    init(difficulty: Difficulty) {
        self.difficulty = difficulty
        _round = State(initialValue: FlaggleRound(difficulty, from: Atlas.shared.countries))
    }

    /// Room for every name, up to a little under half the screen. On a small phone the rest are dealt a tray at a time.
    private func trayRows(_ size: CGSize) -> Int {
        let most = max(3, Int(size.height * 0.45 / (Chip.height + Chip.gap)))
        let all = Chip.rows(round.dealt, width: size.width - 32)
        // The button for the rest is as tall as a row, so one more row of names can have its place.
        return all <= most + 1 ? all : most
    }

    var body: some View {
        Group {
            if let result {
                FlaggleResult(round: round, score: result.score, isBest: result.best, again: restart) { dismiss() }
            } else {
                game
            }
        }
        .background(Theme.paper.ignoresSafeArea())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var game: some View {
        GeometryReader { geo in
            let rows = trayRows(geo.size)
            let hand = Chip.fitting(round.names, width: geo.size.width - 32, rows: rows)
            VStack(spacing: 10) {
                header
                board
                tray(hand, rows: rows)
            }
            .padding(.horizontal, 16)
            .overlay(alignment: .topLeading) {
                if let drag {
                    Chip(code: drag.code, lifted: true, pointer: smallFlags)
                        .position(x: drag.at.x, y: drag.at.y - Self.lift)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(.named("game"))
        }
    }

    /// The name rides above the finger so it can be read, and it is the name that is aimed.
    private static let lift: CGFloat = 38

    /// A name would hide a small flag completely, so there it hangs below and points up at its target.
    private var smallFlags: Bool {
        (BoardLayout.frames(count: round.flags.count, in: boardFrame.size).first?.height ?? 0) < 64
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                .accessibilityLabel("Leave the game")
            TimelineView(.periodic(from: start, by: 1)) { t in
                Text(max(0, t.date.timeIntervalSince(start)).clock).font(.title2.weight(.medium)).monospacedDigit()
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(Theme.wrong)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .center)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(round.matched.count) of \(round.flags.count)").font(.subheadline.weight(.semibold))
                Text(round.mistakes == 1 ? "1 mistake" : "\(round.mistakes) mistakes").font(.caption).foregroundStyle(Theme.haze)
            }
            .monospacedDigit()
        }
        .foregroundStyle(Theme.ink)
        .frame(height: 48)
    }

    private var board: some View {
        GeometryReader { geo in
            let frames = BoardLayout.frames(count: round.flags.count, in: geo.size)
            let over = drag.flatMap { target(at: $0.at) }
            ZStack(alignment: .topLeading) {
                ForEach(Array(round.flags.enumerated()), id: \.element) { i, code in
                    let done = round.matched.contains(code)
                    BoardFlag(code: code, done: done, showName: frames[i].width > 84, hovering: over == code, ready: held != nil && !done)
                        .frame(width: frames[i].width, height: frames[i].height)
                        .offset(x: shaking == code ? 7 : 0)
                        .animation(shaking == code ? .linear(duration: 0.06).repeatCount(5, autoreverses: true) : .default, value: shaking)
                        .position(x: frames[i].midX, y: frames[i].midY)
                        .zIndex(over == code ? 1 : 0)
                        .onTapGesture { if let held { place(held, on: code) } }
                }
            }
            .onAppear { boardFrame = geo.frame(in: .named("game")) }
            .onChange(of: geo.frame(in: .named("game"))) { _, new in boardFrame = new }
        }
    }

    private func tray(_ hand: [String], rows: Int) -> some View {
        VStack(spacing: 6) {
            FlowLayout(spacing: Chip.gap) {
                ForEach(hand, id: \.self) { code in
                    Chip(code: code, selected: held == code)
                        .opacity(drag?.code == code ? 0.25 : 1)
                        .gesture(
                            DragGesture(minimumDistance: 4, coordinateSpace: .named("game"))
                                .onChanged { drag = (code, $0.location); held = nil }
                                .onEnded { v in
                                    if let t = target(at: v.location) { place(code, on: t) }
                                    withAnimation(.easeOut(duration: 0.15)) { drag = nil }
                                }
                        )
                        .onTapGesture { held = held == code ? nil : code }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Atlas.shared[code].spokenName)
                        .accessibilityHint("Select, then choose a flag")
                        .accessibilityAddTraits(held == code ? [.isButton, .isSelected] : .isButton)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CGFloat(rows) * (Chip.height + Chip.gap), alignment: .top)
            if hand.count < round.names.count {
                Button {
                    held = nil
                    withAnimation(.easeInOut(duration: 0.2)) { round.cycle(hand.count) }
                } label: {
                    Label("Show other names (\(round.names.count - hand.count) more)", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .foregroundStyle(Theme.ink)
            }
        }
        .padding(.bottom, 4)
        .sensoryFeedback(.success, trigger: round.matched.count)
        .sensoryFeedback(.error, trigger: round.mistakes)
    }

    private func target(at finger: CGPoint) -> String? {
        let p = CGPoint(x: finger.x - boardFrame.minX, y: finger.y - Self.lift - (smallFlags ? 34 : 0) - boardFrame.minY)
        let frames = BoardLayout.frames(count: round.flags.count, in: boardFrame.size)
        return frames.indices
            .filter { frames[$0].insetBy(dx: -BoardLayout.gap, dy: -BoardLayout.gap).contains(p) && !round.matched.contains(round.flags[$0]) }
            .min { hypot(frames[$0].midX - p.x, frames[$0].midY - p.y) < hypot(frames[$1].midX - p.x, frames[$1].midY - p.y) }
            .map { round.flags[$0] }
    }

    private func place(_ name: String, on flag: String) {
        guard !round.matched.contains(flag) else { return }
        held = nil
        if round.place(name, on: flag) {
            note = ""
            if round.isOver { finish(flag) }
        } else {
            note = "That isn't \(Atlas.shared[name].spokenName)."
            shaking = flag
            Task { try? await Task.sleep(for: .milliseconds(350)); shaking = nil }
        }
    }

    private func finish(_ last: String) {
        let s = Score(seconds: Date.now.timeIntervalSince(start), mistakes: round.mistakes)
        let best = progress.record(s, difficulty)
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            Passage.turn(.only(.country(last))) { withAnimation { result = (s, best) } }
        }
    }

    private func restart() {
        Passage.turn {
            round = FlaggleRound(difficulty, from: Atlas.shared.countries)
            note = ""
            start = max(.now, Passage.clears)
            result = nil
        }
    }
}

private struct BoardFlag: View {
    let code: String
    let done: Bool
    let showName: Bool
    let hovering: Bool
    let ready: Bool

    var body: some View {
        FlagThumb(code: code)
            .opacity(done ? 0.28 : 1)
            .overlay { if hovering { Rectangle().stroke(Theme.ink, lineWidth: 2.5) } }
            .scaleEffect(hovering ? 1.22 : 1)
            .overlay {
                if done {
                    VStack(spacing: 2) {
                        Image(systemName: "checkmark").font(.headline.weight(.heavy))
                        if showName {
                            Text(Atlas.shared[code].spokenName)
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .foregroundStyle(Theme.ink)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .animation(.spring(duration: 0.2), value: hovering)
            .animation(.easeOut(duration: 0.25), value: done)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(done ? "\(Atlas.shared[code].spokenName), matched" : FlagWords.describe(code))
            .accessibilityHint(ready ? "Places the selected name here" : "")
            .accessibilityAddTraits(.isButton)
    }
}

private struct Chip: View {
    let code: String
    var selected = false
    var lifted = false
    var pointer = false

    static let height: CGFloat = 34
    static let gap: CGFloat = 6
    static let pad: CGFloat = 11
    static let font = UIFont.systemFont(ofSize: 14, weight: .semibold)

    var body: some View {
        Text(Atlas.shared[code].spokenName)
            .font(Font(Self.font))
            .lineLimit(1)
            .foregroundStyle(selected ? Theme.paper : Theme.ink)
            .padding(.horizontal, Self.pad)
            .frame(height: Self.height)
            .background(selected ? Theme.ink : Theme.cloud, in: .rect(cornerRadius: 7))
            .overlay(alignment: .top) {
                if pointer {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 9)); p.addLine(to: CGPoint(x: 9, y: 0)); p.addLine(to: CGPoint(x: 18, y: 9)); p.closeSubpath()
                    }
                    .fill(Theme.cloud).frame(width: 18, height: 9).offset(y: -8.5)
                }
            }
            .shadow(color: .black.opacity(lifted ? 0.3 : 0), radius: 8, y: 4)
            .scaleEffect(lifted ? 1.08 : 1)
            .fixedSize()
            .contentShape(.rect)
    }

    /// How many rows it takes to show all of these names.
    static func rows(_ names: [String], width: CGFloat) -> Int {
        (1...12).first { fitting(names, width: width, rows: $0).count == names.count } ?? 12
    }

    /// As many names from the front of the queue as fit in the tray.
    static func fitting(_ names: [String], width: CGFloat, rows: Int) -> [String] {
        var row = 1, x: CGFloat = 0, out: [String] = []
        for code in names {
            let w = ceil((Atlas.shared[code].spokenName as NSString).size(withAttributes: [.font: font]).width) + pad * 2 + 1
            if x > 0, x + w > width { row += 1; x = 0 }
            if row > rows { break }
            x += w + gap
            out.append(code)
        }
        return out
    }
}

/// Lays children out in centred rows, wrapping like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(Int, CGSize)]] {
        var out: [[(Int, CGSize)]] = [[]], x: CGFloat = 0
        for i in subviews.indices {
            let s = subviews[i].sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { out.append([]); x = 0 }
            out[out.count - 1].append((i, s))
            x += s.width + spacing
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        let h = rows(w, subviews).map { ($0.map(\.1.height).max() ?? 0) + spacing }.reduce(0, +) - spacing
        return CGSize(width: w, height: max(0, h))
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for row in rows(b.width, subviews) {
            let total = row.map(\.1.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
            var x = b.minX + (b.width - total) / 2
            for (i, s) in row {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += (row.map(\.1.height).max() ?? 0) + spacing
        }
    }
}

private struct FlaggleResult: View {
    let round: FlaggleRound
    let score: Score
    let isBest: Bool
    let again: () -> Void
    let done: () -> Void

    private var mixups: [FlaggleRound.Mixup] {
        round.mixups.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("All \(round.flags.count) matched").font(.bodoni(34))
                    Text(score.total.clock).font(.bodoni(104, relativeTo: .largeTitle)).padding(.vertical, -6)
                    Text(summary).font(.body)
                }
                if !mixups.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("What you mixed up").font(.bodoni(28))
                        ForEach(mixups, id: \.self) { m in
                            HStack(alignment: .top, spacing: 14) {
                                half(m.name)
                                half(m.flag)
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Flags in this round").font(.bodoni(28))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 12, alignment: .top)], spacing: 14) {
                        ForEach(round.flags.sorted { Atlas.shared[$0].name < Atlas.shared[$1].name }, id: \.self) { half($0) }
                    }
                }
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

    private var summary: String {
        let slips = score.mistakes == 0 ? "No mistakes." :
            "\(score.seconds.clock) on the clock, plus \(score.mistakes * 10) seconds for \(score.mistakes == 1 ? "1 mistake" : "\(score.mistakes) mistakes")."
        return slips + (isBest ? " Your best \(round.difficulty.name.lowercased()) round." : "")
    }

    private func half(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear.aspectRatio(3 / 2, contentMode: .fit).overlay(alignment: .bottomLeading) { FlagThumb(code: code) }
            Text(Atlas.shared[code].spokenName).font(.footnote.weight(.medium))
        }
        .frame(maxWidth: 170, alignment: .leading)
    }
}
