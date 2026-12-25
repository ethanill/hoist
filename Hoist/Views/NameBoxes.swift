import UIKit

/// Where each name goes so that all of them can be seen at once: boxes as long as their words, several to a line.
///
/// The text is as large as will fit. Before it gets small, the flags beside it give up some width.
struct NameBoxes {
    /// How wide the flags' column is.
    private(set) var flags: CGFloat = 0
    /// The size of the text.
    private(set) var size: CGFloat = 0
    /// In the order of the names, measured from the top left of their own space.
    private(set) var frames: [CGRect] = []

    static let edge = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 12)
    private static let gap: CGFloat = 5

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
    }

    /// Fills one line after another. Boxes on a line are all as tall as the tallest.
    private static func flow(_ names: [String], size: CGFloat, tall: CGFloat, width: CGFloat) -> [CGRect] {
        let font = UIFont.systemFont(ofSize: size, weight: .semibold), side = pad(size)
        var out: [CGRect] = [], line = 0, x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        func close() {
            for i in line..<out.count { out[i].size.height = height }
            line = out.count
        }
        for name in names {
            let text = (name as NSString).boundingRect(with: CGSize(width: width - side * 2 - 1, height: .infinity), options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
            let box = CGSize(width: min(width, ceil(text.width) + 1 + side * 2), height: max(tall, ceil(text.height) + 6))
            if x > 0, x + box.width > width {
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
