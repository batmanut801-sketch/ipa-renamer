import SwiftUI

@main
struct IPARenamerApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    // Handles "Open in IPARenamer" / Share > IPARenamer for .ipa files.
                    model.addFiles([url])
                }
        }
    }
}
