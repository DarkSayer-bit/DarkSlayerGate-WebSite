import SwiftUI

/// Réglages : état de l'extension, politique pour les connexions inconnues.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let ext = model.extensionManager

        Form {
            Section("Extension réseau") {
                LabeledContent("Extension système", value: stateLabel(ext.state))
                LabeledContent("Filtre réseau", value: ext.filterEnabled ? "Activé" : "Désactivé")
                LabeledContent("Connexion à l'extension", value: model.isProviderConnected ? "Établie" : "Non connectée")
                if let error = ext.lastError {
                    Text(error).foregroundStyle(Theme.block).font(.footnote)
                }
                HStack {
                    Button("Installer / mettre à jour l'extension") { ext.activateExtension() }
                    Button(ext.filterEnabled ? "Désactiver le filtre" : "Activer le filtre") {
                        ext.filterEnabled ? ext.disableFilter() : ext.enableFilter()
                    }
                    Spacer()
                    Button("Désinstaller l'extension", role: .destructive) { ext.deactivateExtension() }
                }
            }

            Section {
                Picker("Connexions inconnues", selection: $model.configuration.unknownPolicy) {
                    ForEach(UnknownPolicy.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Filtrage actif", isOn: $model.configuration.filteringEnabled)
                Picker("Profil actif", selection: $model.configuration.activeProfile) {
                    ForEach(VigieConstants.defaultProfiles, id: \.self) { Text($0).tag($0) }
                }
            } header: {
                Text("Comportement")
            } footer: {
                Text("Quand l'app Vigie est fermée, les connexions inconnues sont autorisées pour ne jamais couper le Mac ; les règles existantes restent appliquées par l'extension.")
                    .font(.footnote)
                    .foregroundStyle(Theme.dim)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func stateLabel(_ state: ExtensionManager.State) -> String {
        switch state {
        case .unknown: return "…"
        case .notInstalled: return "Non installée"
        case .activating: return "Installation…"
        case .needsApproval: return "En attente d'autorisation"
        case .installed: return "Installée"
        case .failed: return "Erreur"
        }
    }
}
