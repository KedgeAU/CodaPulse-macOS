import SwiftUI

@main
struct CodaPulseApp: App {
    var body: some Scene {
        WindowGroup("CodaPulse") {
            MainWindowView()
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 920, height: 560)
    }
}
