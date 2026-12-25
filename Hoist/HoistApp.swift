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
    enum Tab: String { case flags, learn, flaggle, generator }

    // Launch with "-tab flaggle" to open straight on a tab.
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .flags
    // What is open on the Flags tab. Launch with "-open jp" or "-open about" to start there.
    @State private var flag: [Country] = UserDefaults.standard.string(forKey: "open").flatMap(Atlas.shared.find).map { [$0] } ?? []
    @State private var about = UserDefaults.standard.string(forKey: "open") == "about"

    var body: some View {
        let painted = Binding(get: { tab }, set: { new in
            guard new != tab else { return }
            Passage.turn(keepsTabs: true) { tab = new }
        })
        TabView(selection: painted) {
            IndexView(path: $flag, about: $about).tabItem { Label("Flags", systemImage: "flag") }.tag(Tab.flags)
            LearnView().tabItem { Label("Learn", systemImage: "paintbrush.pointed") }.tag(Tab.learn)
            FlaggleHome(browse: browse).tabItem { Label("Flaggle", systemImage: "puzzlepiece") }.tag(Tab.flaggle)
            GeneratorView().tabItem { Label("Generator", systemImage: "shuffle") }.tag(Tab.generator)
        }
    }

    /// Goes to the Flags tab, at the list and not at a flag that was left open there.
    private func browse() {
        flag = []
        about = false
        tab = .flags
    }
}
