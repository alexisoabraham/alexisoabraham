import SwiftUI

@main
struct NVMeHealthApp: App {
    var body: some Scene {
        WindowGroup("NVMe Health") {
            ContentView()
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
