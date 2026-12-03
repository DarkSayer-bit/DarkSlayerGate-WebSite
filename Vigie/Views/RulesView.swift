import SwiftData
import SwiftUI

/// Liste des règles, avec ajout manuel et activation / désactivation.
struct RulesView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \RuleRecord.createdAt, order: .reverse) private var rules: [RuleRecord]
    @State private var selection: UUID?
    @State private var showingAdd = false
    @State private var search = ""

    private var visibleRules: [RuleRecord] {
        let q = search.lowercased()
        guard !q.isEmpty else { return rules }
        return rules.filter {
            ($0.appName ?? "").lowercased().contains(q) || ($0.host ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text("Règles").font(.system(size: 15, weight: .bold))
                Text("\(rules.count)").foregroundStyle(Theme.dim)
                Spacer()
                TextField("Rechercher…", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                Button {
                    showingAdd = true
                } label: {
                    Label("Nouvelle règle", systemImage: "plus")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            Divider()

            if rules.isEmpty {
                ContentUnavailableView {
                    Label("Aucune règle", systemImage: "list.bullet")
                } description: {
                    Text("Les règles sont créées depuis les alertes, l'inspecteur ou le menu contextuel des connexions.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(visibleRules, selection: $selection) {
                    TableColumn("Active") { rule in
                        Toggle("", isOn: Binding(
                            get: { rule.enabled },
                            set: { rule.enabled = $0; model.rulesDidChange() }
                        ))
                        .labelsHidden()
                    }
                    .width(50)
                    TableColumn("Application") { rule in
                        Text(rule.appKey == nil ? "Toutes les apps" : (rule.appName ?? rule.appKey ?? "?"))
                            .lineLimit(1)
                    }
                    TableColumn("Cible") { rule in
                        Text(rule.targetDescription).font(.vigieMono).foregroundStyle(Theme.mono)
                    }
                    TableColumn("Action") { rule in
                        Text(rule.action.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(rule.action == .allow ? Theme.allow : Theme.block)
                    }
                    .width(80)
                    TableColumn("Profil") { rule in
                        HStack(spacing: 6) {
                            Circle().fill(Theme.profileColor(rule.profile)).frame(width: 7, height: 7)
                            Text(rule.profile)
                        }
                    }
                    .width(110)
                    TableColumn("Expire") { rule in
                        Text(rule.expires.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Jamais")
                            .foregroundStyle(Theme.dim)
                    }
                    .width(130)
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    Button("Supprimer", role: .destructive) { delete(ids) }
                }
                .onDeleteCommand {
                    if let selection { delete([selection]) }
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddRuleSheet { rule in model.addRule(rule, appName: nil) }
        }
    }

    private func delete(_ ids: Set<UUID>) {
        for record in rules where ids.contains(record.id) {
            model.deleteRule(record)
        }
    }
}

/// Création manuelle d'une règle de domaine valable pour toutes les apps.
struct AddRuleSheet: View {
    let onAdd: (FilterRule) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var host = ""
    @State private var includeSubdomains = true
    @State private var action: RuleAction = .block
    @State private var profile = VigieConstants.allProfiles

    var body: some View {
        Form {
            TextField("Domaine ou IP", text: $host, prompt: Text("ex. doubleclick.net"))
            Toggle("Inclure les sous-domaines", isOn: $includeSubdomains)
            Picker("Action", selection: $action) {
                ForEach(RuleAction.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Profil", selection: $profile) {
                Text("Tous les profils").tag(VigieConstants.allProfiles)
                ForEach(VigieConstants.defaultProfiles, id: \.self) { Text($0).tag($0) }
            }
            Text("La règle s'applique à toutes les applications.")
                .font(.footnote)
                .foregroundStyle(Theme.dim)
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Annuler") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Ajouter") {
                    let cleaned = host.trimmingCharacters(in: .whitespaces).lowercased()
                    onAdd(FilterRule(appKey: nil,
                                     scope: includeSubdomains ? .domainAndSubdomains : .domain,
                                     host: cleaned, action: action, profile: profile))
                    dismiss()
                }
                .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}
