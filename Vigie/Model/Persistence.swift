import Foundation
import SwiftData

/// Règle enregistrée (SwiftData). Convertie en `FilterRule` pour l'extension.
@Model
final class RuleRecord {
    @Attribute(.unique) var id: UUID
    var appKey: String?
    var appName: String?
    var scopeRaw: String
    var host: String?
    var actionRaw: String
    var profile: String
    var createdAt: Date
    var expires: Date?
    var enabled: Bool

    init(rule: FilterRule, appName: String?) {
        id = rule.id
        appKey = rule.appKey
        self.appName = appName
        scopeRaw = rule.scope.rawValue
        host = rule.host
        actionRaw = rule.action.rawValue
        profile = rule.profile
        createdAt = Date()
        expires = rule.expires
        enabled = rule.enabled
    }

    var scope: RuleScope {
        get { RuleScope(rawValue: scopeRaw) ?? .domain }
        set { scopeRaw = newValue.rawValue }
    }

    var action: RuleAction {
        get { RuleAction(rawValue: actionRaw) ?? .block }
        set { actionRaw = newValue.rawValue }
    }

    var filterRule: FilterRule {
        FilterRule(id: id, appKey: appKey, scope: scope, host: host, action: action,
                   profile: profile, expires: expires, enabled: enabled)
    }

    /// Texte lisible : « *.spotify.com », « Toutes les connexions »…
    var targetDescription: String {
        switch scope {
        case .domain: return host ?? "?"
        case .domainAndSubdomains: return "*." + (host ?? "?")
        case .wholeApp: return "Toutes les connexions"
        }
    }
}

/// Une connexion terminée (ou bloquée), pour l'historique et les statistiques.
@Model
final class HistoryEntry {
    var flowID: UUID
    var date: Date
    var appKey: String
    var appName: String
    var destination: String
    var remoteAddress: String?
    var remotePort: String?
    var transport: String
    var verdictRaw: String
    var bytesIn: Int
    var bytesOut: Int

    init(connection: LiveConnection) {
        flowID = connection.id
        date = connection.startedAt
        appKey = connection.appKey
        appName = connection.app.name
        destination = connection.destination
        remoteAddress = connection.remoteAddress
        remotePort = connection.remotePort
        transport = connection.transport
        verdictRaw = connection.verdict.rawValue
        bytesIn = Int(clamping: connection.bytesIn)
        bytesOut = Int(clamping: connection.bytesOut)
    }

    var verdict: Verdict { Verdict(rawValue: verdictRaw) ?? .allowed }
}

enum Persistence {
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: RuleRecord.self, HistoryEntry.self)
        } catch {
            fatalError("Base SwiftData impossible à ouvrir : \(error)")
        }
    }()
}
