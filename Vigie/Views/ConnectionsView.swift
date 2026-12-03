import AppKit
import SwiftUI

/// Écran principal : la liste des connexions en direct.
struct ConnectionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let rows = model.visibleConnections

        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.separator)

            if rows.isEmpty {
                ContentUnavailableView {
                    Label("Aucune connexion", systemImage: "network")
                } description: {
                    Text(model.isProviderConnected
                         ? "Les connexions de tes applications apparaîtront ici en temps réel."
                         : "Vigie attend l'extension réseau.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                table(rows, selection: $model.selection)
            }

            statusBar
        }
        .inspector(isPresented: $model.showInspector) {
            InspectorView()
                .inspectorColumnWidth(min: 250, ideal: 280, max: 360)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.showInspector.toggle()
                } label: {
                    Image(systemName: "sidebar.trailing")
                }
                .help("Afficher ou masquer l'inspecteur")
            }
        }
    }

    // MARK: En-tête

    private var header: some View {
        @Bindable var model = model
        return HStack(spacing: 14) {
            Text("Connexions en direct")
                .font(.system(size: 15, weight: .bold))
                .fixedSize()
            LiveBadge(isLive: model.isProviderConnected)
            Picker("", selection: $model.filter) {
                ForEach(ConnectionFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField("Rechercher…", text: $model.searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 190)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 7))
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    // MARK: Tableau

    private func table(_ rows: [LiveConnection], selection: Binding<UUID?>) -> some View {
        Table(rows, selection: selection) {
            TableColumn("Application") { c in
                HStack(spacing: 8) {
                    AppIconView(app: c.app)
                    Text(c.app.name).lineLimit(1)
                }
                .opacity(c.isActive ? 1 : 0.5)
            }
            .width(min: 130, ideal: 170)

            TableColumn("Destination") { c in
                Text(c.destination)
                    .font(.vigieMono)
                    .foregroundStyle(c.verdict == .blocked ? Theme.block : Theme.mono)
                    .lineLimit(1)
                    .help(c.remoteAddress.map { "\($0) : \(c.remotePort ?? "?")" } ?? "")
            }
            .width(min: 160, ideal: 240)

            TableColumn("Port") { c in
                Text("\(c.remotePort ?? "–") \(c.transport)")
                    .font(.vigieMono)
                    .foregroundStyle(Theme.dim)
            }
            .width(min: 60, ideal: 80)

            TableColumn("↑ Envoyé") { c in
                Text(Format.bytes(c.bytesOut)).font(.vigieMono).foregroundStyle(Theme.mono)
            }
            .width(min: 60, ideal: 75)

            TableColumn("↓ Reçu") { c in
                Text(Format.bytes(c.bytesIn)).font(.vigieMono).foregroundStyle(Theme.mono)
            }
            .width(min: 60, ideal: 75)

            TableColumn("Activité") { c in
                Sparkline(values: c.activity, color: c.verdict == .pending ? Theme.pending : Theme.accent)
                    .frame(width: 80, height: 16)
            }
            .width(90)

            TableColumn("État") { c in
                VerdictPill(verdict: c.verdict, isNew: c.isNew && c.verdict == .allowed)
            }
            .width(min: 80, ideal: 90)
        }
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let c = model.connections[id] {
                connectionMenu(c)
            }
        }
    }

    @ViewBuilder
    private func connectionMenu(_ c: LiveConnection) -> some View {
        Button("Bloquer \(c.destination) pour \(c.app.name)") {
            model.addRule(FilterRule(appKey: c.appKey, scope: .domain, host: c.destination, action: .block,
                                     profile: model.configuration.activeProfile), appName: c.app.name)
        }
        Button("Autoriser \(c.destination) pour \(c.app.name)") {
            model.addRule(FilterRule(appKey: c.appKey, scope: .domain, host: c.destination, action: .allow,
                                     profile: model.configuration.activeProfile), appName: c.app.name)
        }
        if let host = c.hostname {
            let root = DomainTools.registrableDomain(host)
            Button("Bloquer *.\(root) pour toutes les apps") {
                model.addRule(FilterRule(appKey: nil, scope: .domainAndSubdomains, host: root, action: .block,
                                         profile: VigieConstants.allProfiles), appName: nil)
            }
        }
        Divider()
        Button("Bloquer toutes les connexions de \(c.app.name)") {
            model.setAppWideAction(.block, for: c.app)
        }
        Divider()
        Button("Copier la destination") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(c.destination, forType: .string)
        }
    }

    // MARK: Barre d'état

    private var statusBar: some View {
        HStack(spacing: 18) {
            Text("\(model.activeCount) connexions actives")
            Text("↑ \(Format.rate(model.rateOut))")
            Text("↓ \(Format.rate(model.rateIn))")
            Text("\(model.blockedToday) bloquées aujourd'hui")
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(Theme.profileColor(model.configuration.activeProfile)).frame(width: 7, height: 7)
                Text("Profil : \(model.configuration.activeProfile)")
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.dim)
        .padding(.horizontal, 16)
        .frame(height: 28)
        .overlay(alignment: .top) { Theme.separator.frame(height: 1) }
    }
}
