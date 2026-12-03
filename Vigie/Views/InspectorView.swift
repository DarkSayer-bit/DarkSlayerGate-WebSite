import Charts
import SwiftData
import SwiftUI

/// Panneau de droite : détails de l'application de la connexion sélectionnée.
struct InspectorView: View {
    @Environment(AppModel.self) private var model
    @Query private var rules: [RuleRecord]

    var body: some View {
        Group {
            if let connection = model.selectedConnection {
                details(for: connection)
            } else {
                ContentUnavailableView("Sélectionne une connexion", systemImage: "cursorarrow.click",
                                       description: Text("Ses détails et ceux de son application s'affichent ici."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.inspector)
    }

    private func details(for c: LiveConnection) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    AppIconView(app: c.app, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.app.name).font(.system(size: 16, weight: .bold))
                        HStack(spacing: 4) {
                            Text(c.app.signingIdentifier ?? "non signé")
                            if c.app.isSigned { Text("· signé ✓") }
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.dim)
                        .lineLimit(1)
                    }
                }

                connectionCard(c)
                trafficCard(c)
                serversCard(c)
                appRuleCard(c)
            }
            .padding(18)
        }
    }

    // MARK: Connexion sélectionnée

    private func connectionCard(_ c: LiveConnection) -> some View {
        Card("Connexion") {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                infoRow("Destination", c.destination, mono: true)
                infoRow("Adresse", "\(c.remoteAddress ?? "?") : \(c.remotePort ?? "?") (\(c.transport))", mono: true)
                infoRow("Sens", c.outbound ? "Sortante" : "Entrante")
                infoRow("Processus", "PID \(c.pid)", mono: true)
                infoRow("Règle", ruleDescription(c))
            }
            .font(.system(size: 12))
        }
    }

    private func infoRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.dim)
            Text(value)
                .font(mono ? .vigieMono : .system(size: 12))
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }

    private func ruleDescription(_ c: LiveConnection) -> String {
        guard let id = c.ruleID, let rule = rules.first(where: { $0.id == id }) else {
            return c.verdict == .pending ? "En attente de décision" : "Aucune (politique par défaut)"
        }
        return "\(rule.action.label) · \(rule.targetDescription)"
    }

    // MARK: Trafic

    private func trafficCard(_ c: LiveConnection) -> some View {
        let series = model.appTraffic[c.appKey] ?? []
        return Card("Trafic (5 dernières min)") {
            Chart {
                ForEach(Array(series.enumerated()), id: \.offset) { index, value in
                    AreaMark(x: .value("t", index), y: .value("octets", value))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.45), Theme.accent.opacity(0.05)],
                                                        startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("t", index), y: .value("octets", value))
                        .foregroundStyle(Theme.accent)
                        .interpolationMethod(.catmullRom)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXScale(domain: 0...59)
            .frame(height: 70)

            HStack {
                Text("Total aujourd'hui").foregroundStyle(Theme.dim)
                Spacer()
                Text(Format.bytes(model.bytesToday[c.appKey] ?? 0)).bold()
            }
            .font(.system(size: 12.5))
        }
    }

    // MARK: Serveurs contactés

    private func serversCard(_ c: LiveConnection) -> some View {
        let destinations = Array(Set(model.connectionsOf(app: c.appKey).map(\.destination))).sorted()
        return Card("Serveurs contactés · \(destinations.count)") {
            ForEach(destinations, id: \.self) { destination in
                let blocked = isBlocked(appKey: c.appKey, destination: destination)
                HStack {
                    Text(destination).font(.vigieMono).foregroundStyle(Theme.mono).lineLimit(1)
                    Spacer()
                    Button {
                        toggle(destination: destination, for: c, currentlyBlocked: blocked)
                    } label: {
                        Image(systemName: blocked ? "xmark" : "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(blocked ? Theme.block : Theme.allow)
                            .frame(width: 22, height: 18)
                            .background((blocked ? Theme.block : Theme.allow).opacity(0.15), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(blocked ? "Autoriser ce serveur" : "Bloquer ce serveur")
                }
            }
        }
    }

    private func isBlocked(appKey: String, destination: String) -> Bool {
        let isIP = DomainTools.isIPAddress(destination)
        let decision = model.decision(appKey: appKey, hostname: isIP ? nil : destination,
                                      address: isIP ? destination : nil)
        if case .block = decision { return true }
        return false
    }

    private func toggle(destination: String, for c: LiveConnection, currentlyBlocked: Bool) {
        // Retire une éventuelle règle « ce domaine » existante, puis crée la règle inverse.
        for record in rules where record.appKey == c.appKey && record.scope == .domain && record.host == destination {
            model.deleteRule(record)
        }
        let rule = FilterRule(appKey: c.appKey, scope: .domain, host: destination,
                              action: currentlyBlocked ? .allow : .block,
                              profile: model.configuration.activeProfile)
        model.addRule(rule, appName: c.app.name)
    }

    // MARK: Règle de l'app

    private enum AppRuleChoice: Hashable {
        case custom, allowAll, blockAll
    }

    private func appRuleCard(_ c: LiveConnection) -> some View {
        let current: AppRuleChoice = {
            switch model.appWideAction(for: c.appKey) {
            case .allow?: return .allowAll
            case .block?: return .blockAll
            case nil: return .custom
            }
        }()
        let binding = Binding<AppRuleChoice>(
            get: { current },
            set: { choice in
                switch choice {
                case .custom: model.setAppWideAction(nil, for: c.app)
                case .allowAll: model.setAppWideAction(.allow, for: c.app)
                case .blockAll: model.setAppWideAction(.block, for: c.app)
                }
            }
        )
        return Card("Règle de l'app") {
            Picker("", selection: binding) {
                Text("Personnalisée").tag(AppRuleChoice.custom)
                Text("Tout autoriser").tag(AppRuleChoice.allowAll)
                Text("Tout bloquer").tag(AppRuleChoice.blockAll)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text("« Personnalisée » applique les règles par domaine ; sinon la règle vaut pour tout le profil \(model.configuration.activeProfile).")
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
