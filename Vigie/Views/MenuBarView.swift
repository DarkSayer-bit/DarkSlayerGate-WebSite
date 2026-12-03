import AppKit
import SwiftUI

/// Fenêtre de la barre de menus : état, profil, dernières connexions bloquées.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var model = model
        let blocked = model.connections.values
            .filter { $0.verdict == .blocked }
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(5)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Vigie").font(.system(size: 15, weight: .bold))
                Spacer()
                LiveBadge(isLive: model.isProviderConnected)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Filtrage").font(.system(size: 11)).foregroundStyle(Theme.dim)
                    Text(model.configuration.filteringEnabled ? "Actif" : "Suspendu").bold()
                }
                Spacer()
                Toggle("", isOn: $model.configuration.filteringEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            HStack(spacing: 16) {
                stat("\(model.activeCount)", "actives")
                stat("↓ " + Format.rate(model.rateIn), "reçu")
                stat("↑ " + Format.rate(model.rateOut), "envoyé")
                stat("\(model.blockedToday)", "bloquées")
            }

            Picker("Profil", selection: $model.configuration.activeProfile) {
                ForEach(VigieConstants.defaultProfiles, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)

            if !blocked.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("DERNIÈRES BLOQUÉES").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.dim)
                    ForEach(Array(blocked)) { c in
                        HStack(spacing: 8) {
                            AppIconView(app: c.app, size: 16)
                            Text(c.app.name).lineLimit(1)
                            Spacer()
                            Text(c.destination).font(.vigieMono).foregroundStyle(Theme.block).lineLimit(1)
                        }
                        .font(.system(size: 12))
                    }
                }
            }

            Divider()
            HStack {
                Button("Ouvrir Vigie") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.dim)
        }
    }
}
