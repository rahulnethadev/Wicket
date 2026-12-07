import SwiftUI

@main
struct WicketApp: App {
    @State private var store = ScoreStore()

    init() {
        Typo.registerFonts()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView()
                .environment(store)
        } label: {
            if let title = store.menuBarTitle {
                // The menu bar ignores colour and opacity, so old data gets a warning mark instead.
                Text(store.isStale ? "⚠︎ \(title)" : title)
            } else {
                Image(systemName: "cricket.ball")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
