import AppKit
import SwiftData
import SwiftUI

@main
struct VigieApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Vigie", id: "main") {
            MainView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onAppear { model.start() }
        }
        .modelContainer(Persistence.container)
        .defaultSize(width: 1220, height: 730)
        .commands {
            CommandMenu("Règles") {
                Button(model.configuration.filteringEnabled ? "Suspendre le filtrage" : "Reprendre le filtrage") {
                    model.configuration.filteringEnabled.toggle()
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                Divider()
                ForEach(VigieConstants.defaultProfiles, id: \.self) { profile in
                    Button("Profil : \(profile)") { model.configuration.activeProfile = profile }
                }
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environment(model)
                .modelContainer(Persistence.container)
                .preferredColorScheme(.dark)
        } label: {
            Image(systemName: model.configuration.filteringEnabled ? "shield.lefthalf.filled" : "shield.slash")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Vigie reste active (barre de menus + alertes) quand on ferme la fenêtre.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
