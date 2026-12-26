import SwiftUI

@main
struct HoistApp: App {
    @State private var progress = Progress()

    init() { Task { _ = await Painter.load() } }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(progress)
        }
    }
}

struct RootView: View {
    enum Tab: String { case flags, games, about }

    @State private var tab: Tab
    // What is open on each tab. Launch with "-open jp" to start at a flag.
    @State private var flag: [Country] = UserDefaults.standard.string(forKey: "open").flatMap(Atlas.shared.find).map { [$0] } ?? []
    @State private var game: [Game]

    /// Launch with "-tab about", "-tab flaggle" or "-tab passport" to open straight on a tab or a game.
    init() {
        let start = UserDefaults.standard.string(forKey: "tab") ?? "", game = Game(rawValue: start)
        _tab = State(initialValue: game != nil ? .games : Tab(rawValue: start) ?? .flags)
        _game = State(initialValue: game.map { [$0] } ?? [])
    }

    var body: some View {
        let painted = Binding(get: { tab }, set: { new in
            guard new != tab else { return }
            Passage.turn(keepsTabs: true) { tab = new }
        })
        TabView(selection: painted) {
            IndexView(path: $flag).tabItem { Label("Flags", systemImage: "flag") }.tag(Tab.flags)
            GamesView(path: $game, browse: browse).tabItem { Label("Games", systemImage: "puzzlepiece") }.tag(Tab.games)
            AboutView().tabItem { Label("About", systemImage: "info.circle") }.tag(Tab.about)
        }
    }

    /// Goes to the Flags tab, at the list and not at a flag that was left open there.
    private func browse() {
        flag = []
        tab = .flags
    }
}
