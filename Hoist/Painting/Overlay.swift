import SwiftUI
import UIKit

/// A window over the pages, for paint, teeth or the world to cross while the page underneath changes.
final class Overlay: UIWindow {
    /// `touches`: whether it keeps what is touched from the pages.
    init(over scene: UIWindowScene, touches: Bool = false) {
        super.init(windowScene: scene)
        windowLevel = .normal + 1
        backgroundColor = .clear
        isUserInteractionEnabled = touches
        accessibilityElementsHidden = true
        let host = UIViewController()
        host.view.backgroundColor = .clear
        rootViewController = host
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ sheet: UIView) {
        sheet.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        rootViewController?.view.addSubview(sheet)
        isHidden = false
    }

    /// Changes the page underneath at once, as what is on top is all the movement there should be.
    static func swap(_ page: () -> Void) {
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain, page)
    }

    /// The window that the pages are in.
    static var pages: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow
    }
}

extension UIView {
    /// Where the tab bar begins, if there is one along the bottom.
    var tabBarTop: CGFloat? {
        if let bar = self as? UITabBar, !bar.isHidden, let window {
            let f = bar.convert(bar.bounds, to: window)
            return f.minY > window.bounds.height * 0.7 && f.minY < window.bounds.height ? f.minY : nil
        }
        for v in subviews { if let y = v.tabBarTop { return y } }
        return nil
    }

    /// Hides everything from here down, so that a tab bar there stays as it is.
    func stop(at floor: CGFloat) {
        let fade = CAGradientLayer()
        fade.frame = bounds
        fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.locations = [0, floor / bounds.height, (floor + 8) / bounds.height].map { NSNumber(value: Double($0)) }
        layer.mask = fade
    }
}
