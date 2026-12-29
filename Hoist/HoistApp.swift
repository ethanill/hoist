import SwiftUI

@main
struct HoistApp: App {
    @State private var progress = Progress()

    init() { Task { if Opening.due { _ = await World.load() } else { _ = await Painter.load() } } }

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
    // What is open on each tab. Launch with "-open jp" to start at a flag, or "-open globe".
    @State private var flag: [FlagStep] =
        UserDefaults.standard.string(forKey: "open").map { $0 == "globe" ? [.globe] : Atlas.shared.find($0).map { [.flag($0)] } ?? [] }
        ?? []
    @State private var game: [Game]
    @State private var opening: Bool

    /// Launch with "-tab about", "-tab flaggle" or "-tab passport" to open straight on a tab or a game.
    init() {
        let start = UserDefaults.standard.string(forKey: "tab") ?? "", game = Game(rawValue: start)
        _tab = State(initialValue: game != nil ? .games : Tab(rawValue: start) ?? .flags)
        // A game that fills the screen is opened by the Games page itself.
        _game = State(initialValue: game.flatMap { $0.fillsScreen ? nil : [$0] } ?? [])
        _opening = State(initialValue: Opening.due && start.isEmpty && UserDefaults.standard.string(forKey: "open") == nil)
    }

    var body: some View {
        let painted = Binding(
            get: { tab },
            set: { new in
                guard new != tab else { return }
                Passage.turn(keepsTabs: true) { tab = new }
            })
        TabView(selection: painted) {
            IndexView(path: $flag).tabItem { Label("Flags", systemImage: "flag") }.tag(Tab.flags)
            GamesView(path: $game, browse: browse).tabItem { Label("Games", systemImage: "puzzlepiece") }.tag(Tab.games)
            AboutView().tabItem { Label("About", systemImage: "info.circle") }.tag(Tab.about)
        }
        .tint(tab == .games && game.last == .gauntlet ? Beast.bone : nil)  // for a menu that is over the beast
        .overlay { if opening { Opening { opening = false }.ignoresSafeArea() } }
    }

    /// Goes to the Flags tab, at the list and not at a flag that was left open there.
    private func browse() {
        flag = []
        tab = .flags
    }
}
