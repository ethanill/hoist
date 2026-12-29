// Draws the app icon. usage: swift Tools/make_icon.swift <out.png> [round]
// `round` is for Android, which cuts its icons to a circle: the flag is moved over, so that all of the star is inside it.
import AppKit
let n = 1024
let c = CGContext(
    data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let over = CommandLine.arguments.last == "round" ? 128.0 : 0, more = over * 512 / 680
c.translateBy(x: over, y: 0)
func fill(_ hex: Int, _ pts: [(Double, Double)]) {
    c.setFillColor(
        CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1))
    c.addLines(between: pts.map { CGPoint(x: $0.0, y: 1024 - $0.1) }); c.closePath(); c.fillPath()
}
// Three real layouts at once: a triangle at the hoist, a cross running to the fly, a canton star.
fill(0x12263A, [(-over, 0), (1024, 0), (1024, 1024), (-over, 1024)])
fill(0xF1F6FA, [(-over, 0), (1024, 0), (1024, 380), (-over, 380)])
fill(0xC8202F, [(-over, 644), (1024, 644), (1024, 1024), (-over, 1024)])
fill(0xFFC72C, [(-over, -more), (680, 512), (-over, 1024 + more)])
fill(0x12263A, [(-over, 116 - more), (526, 512), (-over, 908 + more)])
var star: [(Double, Double)] = []
for i in 0..<10 { let r = i % 2 == 0 ? 150.0 : 57.3, a = Double(i) * .pi / 5; star.append((196 + r * sin(a), 516 - r * cos(a))) }
fill(0xF1F6FA, star)
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: CommandLine.arguments[1]))
