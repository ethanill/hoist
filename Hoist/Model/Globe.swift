import Foundation
import simd

/// Where the figures on the globe stand, and the inks they are drawn with. Made by `Tools/build_globe.sh`.
struct GlobePlace: Decodable, Sendable {
    let code: String
    /// Where it stands when you are as close as you can be: in the middle of its country, or as near as the neighbours allow. A point on a
    /// ball of radius 1.
    let home: [Double]
    /// Where it stands from a little further off, where it is larger and needs more room.
    let near: [Double]
    /// Where it stands when the whole world is in view. Nil for the quarter that step aside, so that the rest can be read.
    let far: [Double]?
    /// From the trailing end to the hands, on a light page and on a dark one.
    let inks, night: [String]

    static let all = Atlas.load("globe/places", [GlobePlace].self)
}

extension SIMD3<Double> {
    init(_ a: [Double]) { self.init(a[0], a[1], a[2]) }
    /// A point on the ball. Longitude 0 faces z.
    init(latitude: Double, longitude: Double) {
        let a = latitude * .pi / 180, b = longitude * .pi / 180
        self.init(cos(a) * sin(b), sin(a), cos(a) * cos(b))
    }
    var latitude: Double { asin(Figure.clamp(y, -1, 1)) * 180 / .pi }
    var longitude: Double { atan2(x, z) * 180 / .pi }
}
