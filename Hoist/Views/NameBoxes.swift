import UIKit

/// Where each name goes so that all of them can be seen at once: boxes as long as their words. A few have a line each, spread over the
/// whole height. More go several to a line.
///
/// The text is as large as will fit. Before it gets small, the flags beside it give up some width.
struct NameBoxes {
    /// How wide the flags' column is.
    private(set) var flags: CGFloat = 0
    /// The size of the text.
    private(set) var size: CGFloat = 0
    /// In the order of the names, measured from the top left of their own space.
    private(set) var frames: [CGRect] = []
    /// How far above or below a box still counts as on it: halfway to the next, so that there are no dead spots.
    private(set) var reach: CGFloat = 2.5

    static let edge = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 12)

    /// - Parameters:
    ///   - room: The space for both columns.
    ///   - most: The largest text to use.
    init(_ names: [String], in room: CGSize, most: CGFloat) {
        let bottom = room.height - Self.edge.top - Self.edge.bottom
        guard room.width > 0, bottom > 0 else { return }
        var share: CGFloat = 0.52
        size = most
        func lay(_ tall: CGFloat) -> Bool {
            flags = min(room.width * share, 268)
            frames = Self.flow(names, size: size, tall: tall, width: room.width - flags - Self.edge.left - Self.edge.right)
            return (frames.last?.maxY ?? 0) <= bottom
        }
        func snug() -> CGFloat { (size * 1.2 + 9).rounded() }
        while !lay(snug()), size > 9 {
            if size > 14 || share <= 0.43 { size -= 0.5 } else { share -= 0.03; size = min(most, size + 1) }
        }
        var tall: CGFloat = 46
        while !lay(tall), tall > snug() { tall -= 1 }

        let across = room.width - flags - Self.edge.left - Self.edge.right
        for t in stride(from: CGFloat(46), through: max(40, snug()), by: -1) where names.count > 1 {
            var alone = Self.flow(names, size: size, tall: t, width: across, gap: 8, alone: true)
            let spare = (bottom - alone.last!.maxY) / CGFloat(names.count - 1)
            guard spare >= 0 else { continue }
            for i in alone.indices { alone[i].origin.y += spare * CGFloat(i) }
            frames = alone
            reach = min((8 + spare) / 2, 20)
            return
        }
        // Room left over goes between the names.
        if tall == 46 {
            for gap in 6...16 {
                let wider = Self.flow(names, size: size, tall: tall, width: across, gap: CGFloat(gap))
                guard (wider.last?.maxY ?? 0) <= bottom else { break }
                frames = wider
                reach = CGFloat(gap) / 2
            }
        }
    }

    /// Fills one line after another, or gives each name a line `alone`. Boxes on a line are all as tall as the tallest.
    private static func flow(_ names: [String], size: CGFloat, tall: CGFloat, width: CGFloat, gap: CGFloat = 5, alone: Bool = false)
        -> [CGRect]
    {
        let font = UIFont.systemFont(ofSize: size, weight: .semibold), side = pad(size)
        var out: [CGRect] = [], line = 0, x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        func close() {
            for i in line..<out.count { out[i].size.height = height }
            line = out.count
        }
        for name in names {
            let text = (name as NSString).boundingRect(
                with: CGSize(width: width - side * 2 - 1, height: .infinity), options: .usesLineFragmentOrigin, attributes: [.font: font],
                context: nil)
            let box = CGSize(width: min(width, ceil(text.width) + 1 + side * 2), height: max(tall, ceil(text.height) + 6))
            if x > 0, alone || x + box.width > width {
                close()
                y += height + gap
                x = 0
                height = 0
            }
            height = max(height, box.height)
            out.append(CGRect(origin: CGPoint(x: x, y: y), size: box))
            x += box.width + gap
        }
        close()
        return out
    }

    /// The space at either end of a box.
    static func pad(_ size: CGFloat) -> CGFloat { (size * 0.6).rounded() }
}
