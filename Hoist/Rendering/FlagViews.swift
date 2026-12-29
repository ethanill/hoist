import SwiftUI
import UIKit

extension UIImage {
    /// A picture from FlagData. Nothing at all if it is not there, which the tests look out for.
    static func bundled(_ path: String, _ type: String = "webp") -> UIImage {
        Atlas.url(path, type).flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage()
    }
}

/// Small pre-rendered flag for lists, grids and games.
struct FlagThumb: View {
    let code: String

    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ code: String) -> UIImage {
        if let hit = cache.object(forKey: code as NSString) { return hit }
        let img = UIImage.bundled("thumbs/\(code)", "png")
        cache.setObject(img, forKey: code as NSString)
        return img
    }

    var body: some View {
        Image(uiImage: Self.image(code))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .shadow(color: .black.opacity(0.28), radius: 0.6)
    }
}

/// Full vector flag. Sharp at any size, and able to pick out one part.
struct FlagCanvas: View {
    let drawing: FlagDrawing
    var highlight: Country.Part?

    var body: some View {
        ZStack {
            VectorCanvas(size: drawing.art.size) { drawing.draw(in: $0) }
            if let h = highlight {
                VectorCanvas(size: drawing.art.size) { ctx in
                    let hit = Set(h.paths), colors = h.colors.map(Set.init)
                    drawing.draw(in: ctx) { i, c in
                        hit.contains(i) && (colors?.contains(c) ?? true) ? c : c.grey.mixed(with: RGB(0.80, 0.86, 0.90), 0.82)
                    }
                }
                .id(h)
                .transition(.opacity)
            }
        }
        .aspectRatio(drawing.art.aspect, contentMode: .fit)
        .shadow(color: .black.opacity(0.28), radius: 1)
        .animation(.easeInOut(duration: 0.25), value: highlight)
    }
}

/// Runs Core Graphics drawing in a space of the given size, scaled to fill the view.
struct VectorCanvas: View {
    let size: CGSize
    let draw: (CGContext) -> Void

    var body: some View {
        Canvas { ctx, actual in
            ctx.withCGContext { cg in
                cg.scaleBy(x: actual.width / size.width, y: actual.height / size.height)
                draw(cg)
            }
        }
    }
}

enum Render {
    /// Bitmap of anything drawn in flag space, `width` pixels across.
    static func image(size: CGSize, width: CGFloat, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let px = CGSize(width: width, height: (width * size.height / size.width).rounded())
        return UIGraphicsImageRenderer(size: px, format: format).image { r in
            r.cgContext.scaleBy(x: px.width / size.width, y: px.height / size.height)
            draw(r.cgContext)
        }
    }
}

/// A flag drawn the way flag laws draw it: with its hoist and fly measured.
struct MeasuredFlag<Flag: View>: View {
    let ratio: String
    let aspect: Double
    @ViewBuilder let flag: Flag

    private var units: (hoist: String, fly: String) {
        let p = ratio.split(separator: ":").map(String.init)
        return (p.first ?? "", p.last ?? "")
    }

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                DimensionLine(label: units.hoist, axis: .vertical).frame(width: 18)
                flag.aspectRatio(aspect, contentMode: .fit)
            }
            GridRow {
                Color.clear.frame(width: 18, height: 18)
                DimensionLine(label: units.fly, axis: .horizontal).frame(height: 18)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct DimensionLine: View {
    let label: String
    let axis: Axis

    var body: some View {
        ZStack {
            Canvas { ctx, s in
                var p = Path()
                if axis == .horizontal {
                    p.move(to: CGPoint(x: 0.5, y: 3)); p.addLine(to: CGPoint(x: 0.5, y: s.height - 3))
                    p.move(to: CGPoint(x: s.width - 0.5, y: 3)); p.addLine(to: CGPoint(x: s.width - 0.5, y: s.height - 3))
                    p.move(to: CGPoint(x: 0, y: s.height / 2)); p.addLine(to: CGPoint(x: s.width, y: s.height / 2))
                } else {
                    p.move(to: CGPoint(x: 3, y: 0.5)); p.addLine(to: CGPoint(x: s.width - 3, y: 0.5))
                    p.move(to: CGPoint(x: 3, y: s.height - 0.5)); p.addLine(to: CGPoint(x: s.width - 3, y: s.height - 0.5))
                    p.move(to: CGPoint(x: s.width / 2, y: 0)); p.addLine(to: CGPoint(x: s.width / 2, y: s.height))
                }
                ctx.stroke(p, with: .color(Theme.haze), lineWidth: 1)
            }
            Text(label)
                .font(.bodoni(17, relativeTo: .caption))
                .foregroundStyle(Theme.haze)
                .padding(.horizontal, 5)
                .background(Theme.paper)
                .fixedSize()
        }
        .accessibilityHidden(true)
    }
}
