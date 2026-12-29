import CoreGraphics

/// The flags that count the chances in a game against the clock: a dove for one that is left, and the Jolly Roger for one that is gone.
/// Tools/build_web.swift gives them to the website as well.
struct ChanceFlag {
    struct Shape {
        let colour: RGB
        /// Its outline. A hole in it goes round the other way.
        let d: String
        let path: CGPath

        init(_ colour: String, _ d: String) { (self.colour, self.d, path) = (RGB(hex: colour), d, .flag(d)) }
    }

    /// From the back to the front.
    let shapes: [Shape]

    static let size = CGSize(width: 48, height: 32)
    private static let cloth = "M0 0L48 0 48 32 0 32Z"

    static let left = ChanceFlag(shapes: [
        Shape("#5b9bd8", cloth),
        // The dove, which looks to the hoist as animals on flags do, and the olive branch in its beak.
        Shape(
            "#ffffff",
            """
            M8.6 14.2L11.2 12.3C11.6 10 14 8.8 16.2 9.4C18.2 10 19.2 11.6 20.4 13C20.2 8.6 22.8 4.2 29.6 2\
            C29.8 3.4 29.7 4.7 29.4 5.8C31 5.2 32.6 5 34 5.2C33.6 6.8 32.9 8.2 31.9 9.4C33.2 9.2 34.5 9.3 35.6 9.7\
            C34.8 12.5 33 15 30.6 16.8C33.5 17.6 36 17.3 38.2 16.2L43.2 14.6 41.8 17.6 44 19.2 41 20.6 41.6 23.4 36.8 22.2\
            C32.5 26.6 24.5 28.4 18.8 25.2C14.6 22.8 12.7 19.2 12 15.4ZM15.5 11.7C15.5 11.2 15.1 10.8 14.6 10.8\
            C14.1 10.8 13.7 11.2 13.7 11.7C13.7 12.2 14.1 12.6 14.6 12.6C15.1 12.6 15.5 12.2 15.5 11.7Z
            """),
        Shape(
            "#1f6b3a",
            """
            M8.8 13.6L4.6 19.6C4.3 20.1 5 20.5 5.3 20L9.6 14.2ZM7.2 15.6C5 15.8 3.5 14.9 2.8 13C5 12.6 6.7 13.5 7.2 15.6ZM5.9 17.8\
            C3.7 18.3 2 17.6 1 15.9C3.1 15.2 5 15.9 5.9 17.8ZM7.3 16.6C8.7 17.9 8.9 19.6 7.9 21.3C6.4 20.1 6.2 18.3 7.3 16.6Z
            """)
    ])
    static let lost = ChanceFlag(shapes: [
        Shape("#0b0c0e", cloth),
        Shape(
            "#ffffff",
            """
            M24 1.8C29 1.8 32.1 5.2 32.1 9.5C32.1 12.2 30.9 14 28.8 15\
            L28.8 18 26.2 18 26.2 16.2 25.3 16.2 25.3 18 22.7 18 22.7 16.2 21.8 16.2 21.8 18 19.2 18 19.2 15\
            C17.1 14 15.9 12.2 15.9 9.5C15.9 5.2 19 1.8 24 1.8ZM22.9 10.3C22.9 8.9 21.9 7.8 20.7 7.8C19.4 7.8 18.4 8.9 18.4 10.3\
            C18.4 11.6 19.4 12.7 20.7 12.7C21.9 12.7 22.9 11.6 22.9 10.3ZM29.6 10.3C29.6 8.9 28.6 7.8 27.3 7.8\
            C26.1 7.8 25.1 8.9 25.1 10.3C25.1 11.6 26.1 12.7 27.3 12.7C28.6 12.7 29.6 11.6 29.6 10.3ZM24 12.6L22.7 14.8 25.3 14.8Z\
            M14.1 19.1L34.7 25.4C35.1 22 39.7 23.9 36.2 27.2C37.2 31.9 32.4 31 33.9 27.9L13.3 21.6C12.9 25 8.3 23.1 11.8 19.8\
            C10.8 15.1 15.6 16 14.1 19.1ZM13.3 25.4L33.9 19.1C32.4 16 37.2 15.1 36.2 19.8C39.7 23.1 35.1 25 34.7 21.6L14.1 27.9\
            C15.6 31 10.8 31.9 11.8 27.2C8.3 23.9 12.9 22 13.3 25.4Z
            """)
    ])

    func draw(in cg: CGContext) {
        for s in shapes {
            cg.setFillColor(red: s.colour.r, green: s.colour.g, blue: s.colour.b, alpha: 1)
            cg.addPath(s.path)
            cg.fillPath()
        }
    }
}
