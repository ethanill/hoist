import Foundation

/// The words of the About page, and where each flag's history and meanings come from.
struct Sources: Decodable, Sendable {
    struct Link: Decodable, Hashable, Sendable {
        let title: String
        let url: URL
        /// What it is, for the main sources, or what goes before the name of who built Hoist.
        let about: String?
    }

    struct Passage: Decodable, Hashable, Sendable {
        let title: String
        let text: String
        let link: Link?
    }

    let about: [Passage]
    let by: Link
    let main: [Link]
    let flags: [String: [Link]]

    static let shared = Atlas.load("sources", Sources.self)
}
