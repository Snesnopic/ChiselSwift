import SwiftUI
import SwiftData

@main
struct ChiselApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(ChiselAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("Chisel", id: "main") {
            MainNavigationContainerView()
        }
        .modelContainer(for: CompressionStat.self)
        .handlesExternalEvents(matching: ["*"])
        .withMacOSCommands()

        Settings {
            SettingsView()
        }

        Window("About", id: "about") {
            AboutView(viewModel: ChiselViewModel())
        }
        .handlesExternalEvents(matching: [])
        #else
        WindowGroup(id: "main") {
            MainNavigationContainerView()
        }
        .modelContainer(for: CompressionStat.self)
        #endif
    }
}

#if os(macOS)
extension Scene {
    func withMacOSCommands() -> some Scene {
        self
            .commands {
                CommandGroup(replacing: .appInfo) {
                    AboutMenuButton()
                }
            }
    }
}

struct AboutMenuButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About Chisel") {
            openWindow(id: "about")
        }
    }
}
#endif
