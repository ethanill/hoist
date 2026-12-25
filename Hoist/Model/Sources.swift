import Foundation

/// The words of the About page, and where each flag's history and meanings come from.
struct Sources: Decodable, Sendable {
    struct Link: Decodable, Hashable, Sendable {
        let title: String
        let url: URL
        /// What it is. Only the main sources have one.
        let about: String?
    }

    struct Passage: Decodable, Hashable, Sendable {
        let title: String
        let text: String
        let link: Link?
    }

    let about: [Passage]
    let main: [Link]
    let flags: [String: [Link]]

    static let shared = Atlas.load("sources", Sources.self)
}
