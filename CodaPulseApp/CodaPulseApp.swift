import SwiftUI

@main
struct CodaPulseApp: App {
    var body: some Scene {
        WindowGroup("CodaPulse") {
            MainWindowView()
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 920, height: 560)
    }
}
