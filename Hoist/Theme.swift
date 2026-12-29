import SwiftUI

/// Flags are the only bright colour in the app. Everything else is paper and ink, and paint
/// never touches a flag that someone is studying, so its colours can be judged as they are.
enum Theme {
    static let paper = adaptive(0xFDFDFE, 0x0D1218)
    static let cloud = adaptive(0xEEF2F6, 0x1B242D)
    static let ink = adaptive(0x0D1117, 0xEEF2F6)
    static let haze = adaptive(0x55626E, 0x9DABB8)
    static let line = adaptive(0xD3DBE2, 0x34404B)
    /// The yellow of signal flag Q. Used only to mark flags the reader has mastered.
    static let signal = Color(red: 1, green: 0.78, blue: 0.17)
    static let right = adaptive(0x1B7A4B, 0x6FD3A0)
    static let wrong = adaptive(0xB7281F, 0xFF8A7E)

    // The passport: its cover, what is printed on that, its pages, and the inks of its stamps.
    static let cover = adaptive(0x1B2C44, 0x32475F)
    static let gilt = adaptive(0xDBE3EC, 0xDBE3EC)
    static let leaf = adaptive(0xF1F5F8, 0x1A232C)
    static func ink(_ i: Stamp.Ink) -> Color { inks[i]! }
    private static let inks: [Stamp.Ink: Color] = [
        .blue: adaptive(0x274B8A, 0x92B2EA), .green: adaptive(0x1E6A49, 0x7FC8A3), .red: adaptive(0xA5342F, 0xEE978D),
        .violet: adaptive(0x5D3F88, 0xBFA3E4), .black: adaptive(0x2B313A, 0xC5CED8), .gold: adaptive(0xA67A10, 0xCFA548)
    ]

    // The maps of Orienteering: the sea and the strokes on it, land that is only there for company with its edge, a country in play, one
    // that has its flag, and the one being pointed at.
    static let sea = adaptive(0xE9EFF5, 0x121B24)
    static let tide = adaptive(0x7D93AA, 0x6D879F)
    static let land = adaptive(0xDBE2EA, 0x1D2832)
    static let shore = adaptive(0xC3CDD8, 0x2D3A46)
    static let home = adaptive(0x8B9CAE, 0x5B6F83)
    static let won = adaptive(0xB9C5D1, 0x334353)
    static let aim = adaptive(0x52677D, 0xA9BDD0)

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        func ui(_ v: Int) -> UIColor {
            UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}

/// Bodoni for titles: thick and thin strokes, like the brush. It comes with iOS.
private let titleFace = "BodoniSvtyTwoITCTT-Book"

extension Font {
    static func bodoni(_ size: CGFloat, relativeTo style: TextStyle = .title) -> Font { .custom(titleFace, size: size, relativeTo: style) }
    /// Always this size, for words that are part of a picture.
    static func bodoni(fixed size: CGFloat) -> Font { .custom(titleFace, fixedSize: size) }
}

extension UIFont {
    static func bodoni(_ size: CGFloat) -> UIFont { UIFont(name: titleFace, size: size) ?? .systemFont(ofSize: size) }
}

extension Color {
    init(_ c: RGB) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b) }
}

extension RGB {
    func mixed(with o: RGB, _ t: Double) -> RGB {
        RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    }
}

struct FilledButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.paper)
            .background(Theme.ink.opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.35), in: .rect(cornerRadius: 10))
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.ink)
            .background(Theme.cloud.opacity(configuration.isPressed ? 0.6 : 1), in: .rect(cornerRadius: 10))
    }
}

extension View {
    /// The common page background.
    func paperPage() -> some View {
        background(Theme.paper.ignoresSafeArea())
            .toolbarBackground(Theme.paper, for: .navigationBar)
    }

    /// For a scrolling page with no navigation bar. What scrolls off the top fades out before it reaches the clock.
    func withoutBar() -> some View {
        toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0)
                    .background(Theme.paper, ignoresSafeAreaEdges: .top)
                    .overlay(alignment: .top) { PageFade() }
            }
    }
}

/// Softens the edge where a scrolling page passes under something pinned.
struct PageFade: View {
    var body: some View {
        LinearGradient(colors: [Theme.paper, Theme.paper.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: 18)
            .allowsHitTesting(false)
    }
}

/// What game this is, over how it is going, for the bar of a game that fills the screen.
struct GameTitle: View {
    let name, tally: String
    init(_ name: String, _ tally: String) { (self.name, self.tally) = (name, tally) }

    var body: some View {
        VStack(spacing: 0) {
            Text(name).font(.bodoni(20, relativeTo: .headline)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            Text(tally).font(.caption).monospacedDigit().foregroundStyle(Theme.haze)
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)  // the bar does not grow
    }
}

/// A page's name in its navigation bar.
struct PageTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.bodoni(25, relativeTo: .title2)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
    }
}
