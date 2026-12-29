import SwiftUI
import UIKit

/// Picks things up, some of them out of a column that scrolls. Put it behind everything that can be picked up.
///
/// In the column, a finger heading out to the side drags, even at a steep slant, and one going up or down scrolls. A short
/// press picks up whichever way it then goes. SwiftUI's own drag cannot share a touch with a scroll view like this.
struct SidewaysDrag: UIViewRepresentable {
    enum Event {
        case lift(CGPoint), move(CGPoint), drop(CGPoint), cancel
        /// Pressed for a moment and let go without moving.
        case tap(CGPoint)
    }

    enum Way { case any, right }

    /// Which way a finger has to go from this point to drag, or nil where there is nothing to pick up.
    let way: (CGPoint) -> Way?
    let handle: (Event) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.arrived = { [weak c = context.coordinator] in c?.listen(on: $0) }
        context.coordinator.probe = v
        return v
    }

    func updateUIView(_ v: Probe, context: Context) { context.coordinator.parent = self }

    /// Finds the outermost view of the page, since touches on the columns never reach a view behind them.
    final class Probe: UIView {
        var arrived: ((UIView?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { arrived?(nil); return }
            var v: UIView = self
            while let x = v.superview, !(x is UIWindow) { v = x }
            arrived?(v)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SidewaysDrag
        weak var probe: Probe?
        private weak var page: UIView?
        private let pan = UIPanGestureRecognizer(), press = UILongPressGestureRecognizer()
        private var start = CGPoint.zero, at = CGPoint.zero, moved = false
        private var link: CADisplayLink?, edgeSince: CFTimeInterval?

        init(_ parent: SidewaysDrag) {
            self.parent = parent
            super.init()
            pan.maximumNumberOfTouches = 1
            press.minimumPressDuration = 0.22
            press.allowableMovement = 6
            for g in [pan, press] {
                g.delegate = self
                g.addTarget(self, action: #selector(pulled))
            }
        }

        func listen(on view: UIView?) {
            for g in [pan, press] { g.view?.removeGestureRecognizer(g); view?.addGestureRecognizer(g) }
            page = view
            if view == nil { rest() }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let probe, link == nil else { return false }
            let p = touch.location(in: probe)
            guard parent.way(p) != nil else { return false }
            start = p
            return true
        }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard link == nil, let probe, let way = parent.way(start) else { return false }
            guard g === pan, way == .right else { return true }
            let p = pan.location(in: probe)
            return p.x - start.x > abs(p.y - start.y) * 0.55
        }

        /// A column waits to scroll until it is known that the finger is not dragging.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            g === pan && (other.view as? UIScrollView)?.panGestureRecognizer === other
        }

        @objc private func pulled(_ g: UIGestureRecognizer) {
            guard let probe else { return }
            at = g.location(in: probe)
            if hypot(at.x - start.x, at.y - start.y) > 5 { moved = true }
            switch g.state {
            case .began:
                moved = g === pan
                parent.handle(.lift(start))
                parent.handle(.move(at))
                edgeSince = nil
                link = CADisplayLink(target: self, selector: #selector(tick))
                link?.add(to: .main, forMode: .common)
            case .changed:
                parent.handle(.move(at))
            case .ended:
                rest()
                parent.handle(moved ? .drop(at) : .tap(start))
            case .cancelled, .failed:
                rest()
                parent.handle(.cancel)
            default: break
            }
        }

        private func rest() {
            link?.invalidate()
            link = nil
        }

        /// Held near the top or bottom of the column for a moment, it scrolls along.
        @objc private func tick(_ link: CADisplayLink) {
            guard let probe, let page else { return }
            for column in Self.columns(in: page) {
                guard let holder = column.superview else { continue }
                let seen = holder.convert(column.frame, to: probe)
                guard seen.contains(at), !(seen.minX...seen.maxX).contains(start.x) else { continue }
                // A column runs on behind the home bar, past the end of the probe.
                let way: CGFloat = at.y < seen.minY + 60 ? -1 : at.y > min(seen.maxY, probe.bounds.maxY) - 60 ? 1 : 0
                guard way != 0 else { break }
                let since = edgeSince ?? link.timestamp
                edgeSince = since
                if link.timestamp - since > 0.3 {
                    let inset = column.adjustedContentInset
                    let last = max(-inset.top, column.contentSize.height + inset.bottom - column.bounds.height)
                    column.contentOffset.y = min(
                        max(column.contentOffset.y + way * 420 * (link.targetTimestamp - link.timestamp), -inset.top), last)
                    parent.handle(.move(at))
                }
                return
            }
            edgeSince = nil
        }

        private static func columns(in view: UIView) -> [UIScrollView] {
            view.subviews.flatMap { ($0 as? UIScrollView).map { [$0] } ?? columns(in: $0) }
        }
    }
}
