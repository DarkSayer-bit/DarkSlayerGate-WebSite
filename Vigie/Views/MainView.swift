import AppKit
import SwiftData
import SwiftUI

struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 216, max: 260)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.window)
                .safeAreaInset(edge: .top, spacing: 0) {
                    SetupBanner()
                }
        }
        .frame(minWidth: 960, minHeight: 560)
    }

    @ViewBuilder
    private var detail: some View {
        switch model.section {
        case .live:
            ConnectionsView()
        case .apps:
            AppsView()
        case .map:
            ComingSoonView(title: "Carte du monde", systemImage: "globe.europe.africa",
                           detail: "La carte des serveurs contactés arrive avec la phase 4 (géolocalisation des IP).")
        case .graph:
            ComingSoonView(title: "Graphe des liens", systemImage: "point.3.connected.trianglepath.dotted",
                           detail: "Le graphe applications → serveurs arrive avec la phase 4.")
        case .stats:
            ComingSoonView(title: "Statistiques", systemImage: "chart.bar.xaxis",
                           detail: "Les statistiques détaillées arrivent avec la phase 4.")
        case .rules:
            RulesView()
        case .blocked:
            HistoryView(onlyBlocked: true)
        case .history:
            HistoryView(onlyBlocked: false)
        case .settings:
            SettingsView()
        }
    }
}

/// Bandeau qui guide l'installation de l'extension et l'activation du filtre.
struct SetupBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ext = model.extensionManager
        if let message = message(ext) {
            HStack(spacing: 12) {
                Image(systemName: icon(ext))
                    .foregroundStyle(Theme.pending)
                    .font(.system(size: 16))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if let action = actionLabel(ext) {
                    Button(action) { perform(ext) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.pending.opacity(0.12))
            .overlay(alignment: .bottom) { Theme.separator.frame(height: 1) }
        }
    }

    private func message(_ ext: ExtensionManager) -> String? {
        switch ext.state {
        case .unknown:
            return nil
        case .notInstalled:
            return "L'extension réseau de Vigie n'est pas encore installée."
        case .activating:
            return "Installation de l'extension réseau…"
        case .needsApproval:
            return "Autorise l'extension dans Réglages Système › Général › Ouverture et extensions › Extensions réseau, puis reviens ici."
        case .failed(let error):
            return error
        case .installed:
            if !ext.filterEnabled {
                return "L'extension est installée mais le filtre est désactivé. Accepte la demande « Filtrer le contenu réseau »."
            }
            if !model.isProviderConnected {
                return "Connexion à l'extension en cours…"
            }
            return nil
        }
    }

    private func icon(_ ext: ExtensionManager) -> String {
        if case .failed = ext.state { return "exclamationmark.triangle.fill" }
        return "shield.lefthalf.filled.badge.checkmark"
    }

    private func actionLabel(_ ext: ExtensionManager) -> String? {
        switch ext.state {
        case .notInstalled: return "Installer l'extension"
        case .failed: return "Réessayer"
        case .needsApproval: return "Ouvrir les Réglages"
        case .installed where !ext.filterEnabled: return "Activer le filtre"
        default: return nil
        }
    }

    private func perform(_ ext: ExtensionManager) {
        switch ext.state {
        case .needsApproval:
            if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        case .installed:
            ext.enableFilter()
        default:
            ext.activateExtension()
        }
    }
}
