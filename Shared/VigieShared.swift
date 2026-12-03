// Code partagé entre l'app Vigie et l'extension système VigieFilter :
// modèles échangés par XPC, règles de filtrage et protocoles XPC.

import Foundation

// MARK: - Constantes

enum VigieConstants {
    /// Nom du service Mach publié par l'extension (lu dans l'Info.plist, qui le tient de project.yml).
    static var machServiceName: String {
        Bundle.main.object(forInfoDictionaryKey: "VigieMachServiceName") as? String
            ?? "VIGIEDEV00.com.vigie.filter.xpc"
    }

    static var appBundleIdentifier: String {
        Bundle.main.object(forInfoDictionaryKey: "VigieAppBundleIdentifier") as? String ?? "com.vigie.app"
    }

    static var filterBundleIdentifier: String {
        Bundle.main.object(forInfoDictionaryKey: "VigieFilterBundleIdentifier") as? String ?? "com.vigie.app.filter"
    }

    /// Délai au-delà duquel une connexion en attente de décision est bloquée.
    static let promptTimeout: TimeInterval = 30

    /// Profil qui s'applique quel que soit le profil actif.
    static let allProfiles = "Tous"
    static let defaultProfiles = ["Maison", "Travail", "Wi-Fi public"]
}

// MARK: - Connexions

enum Verdict: String, Codable, Hashable {
    case allowed
    case blocked
    case pending
}

enum FlowEventKind: String, Codable, Hashable {
    /// Nouvelle connexion (contient toutes les infos).
    case opened
    /// Décision prise après une alerte.
    case decided
    /// Compteurs d'octets mis à jour.
    case statistics
    /// Connexion fermée.
    case closed
}

/// Événement envoyé par l'extension à l'app. Pour `statistics` et `closed`,
/// seuls `id`, `date` et les compteurs sont significatifs.
struct FlowEvent: Codable, Hashable, Identifiable {
    var id: UUID
    var kind: FlowEventKind
    var date: Date
    var pid: Int32 = 0
    var signingIdentifier: String?
    var processPath: String?
    var isSigned: Bool = false
    var hostname: String?
    var remoteAddress: String?
    var remotePort: String?
    var transport: String = "TCP"
    var outbound: Bool = true
    var verdict: Verdict = .allowed
    var ruleID: UUID?
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0

    /// Clé stable identifiant l'application (identifiant de signature, sinon chemin).
    var appKey: String {
        FlowEvent.appKey(signingIdentifier: signingIdentifier, processPath: processPath, pid: pid)
    }

    static func appKey(signingIdentifier: String?, processPath: String?, pid: Int32) -> String {
        if let s = signingIdentifier, !s.isEmpty { return s }
        if let p = processPath, !p.isEmpty { return p }
        return "pid:\(pid)"
    }

    /// Domaine si connu, sinon adresse IP.
    var destination: String {
        if let h = hostname, !h.isEmpty { return h }
        return remoteAddress ?? "?"
    }
}

// MARK: - Règles

enum RuleScope: String, Codable, CaseIterable, Hashable {
    /// Ce domaine (ou cette IP) uniquement.
    case domain
    /// Le domaine et tous ses sous-domaines.
    case domainAndSubdomains
    /// Toutes les connexions de l'application.
    case wholeApp

    var label: String {
        switch self {
        case .domain: return "Ce domaine uniquement"
        case .domainAndSubdomains: return "Domaine et sous-domaines"
        case .wholeApp: return "Toute l'application"
        }
    }
}

enum RuleAction: String, Codable, CaseIterable, Hashable {
    case allow
    case block

    var label: String { self == .allow ? "Autoriser" : "Bloquer" }
}

struct FilterRule: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    /// `nil` = s'applique à toutes les applications.
    var appKey: String?
    var scope: RuleScope
    /// Domaine ou IP (ignoré pour `wholeApp`).
    var host: String?
    var action: RuleAction
    var profile: String = VigieConstants.allProfiles
    var expires: Date?
    var enabled: Bool = true

    func isActive(profile active: String, now: Date = Date()) -> Bool {
        guard enabled else { return false }
        if let expires, expires < now { return false }
        return profile == VigieConstants.allProfiles || profile == active
    }

    func matches(appKey key: String, hostname: String?, address: String?) -> Bool {
        if let appKey, appKey != key { return false }
        switch scope {
        case .wholeApp:
            return appKey != nil
        case .domain:
            guard let h = host?.lowercased(), !h.isEmpty else { return false }
            return hostname?.lowercased() == h || address?.lowercased() == h
        case .domainAndSubdomains:
            guard let h = host?.lowercased(), !h.isEmpty else { return false }
            if address?.lowercased() == h { return true }
            guard let name = hostname?.lowercased() else { return false }
            return name == h || name.hasSuffix("." + h)
        }
    }

    /// Plus la règle est précise, plus elle est prioritaire.
    var specificity: Int {
        var s: Int
        switch scope {
        case .domain: s = 30
        case .domainAndSubdomains: s = 20 + min((host ?? "").count, 9)
        case .wholeApp: s = 10
        }
        if appKey != nil { s += 100 }
        return s
    }
}

enum UnknownPolicy: String, Codable, CaseIterable, Hashable {
    /// Afficher une alerte « Autoriser / Bloquer ».
    case ask
    /// Autoriser silencieusement (mode observation).
    case allow
    /// Bloquer silencieusement.
    case block

    var label: String {
        switch self {
        case .ask: return "Demander"
        case .allow: return "Autoriser (observer seulement)"
        case .block: return "Bloquer"
        }
    }
}

/// Configuration poussée par l'app vers l'extension.
struct FilterConfiguration: Codable, Hashable {
    var filteringEnabled: Bool = true
    var unknownPolicy: UnknownPolicy = .ask
    var activeProfile: String = "Maison"
    var rules: [FilterRule] = []
}

enum RuleDecision: Equatable {
    case allow(UUID)
    case block(UUID)
    case unknown
}

enum RuleEvaluator {
    static func evaluate(rules: [FilterRule], profile: String, appKey: String,
                         hostname: String?, address: String?, now: Date = Date()) -> RuleDecision {
        var best: FilterRule?
        for rule in rules where rule.isActive(profile: profile, now: now)
            && rule.matches(appKey: appKey, hostname: hostname, address: address) {
            guard let current = best else { best = rule; continue }
            if rule.specificity > current.specificity
                || (rule.specificity == current.specificity && rule.action == .block) {
                best = rule
            }
        }
        guard let rule = best else { return .unknown }
        return rule.action == .allow ? .allow(rule.id) : .block(rule.id)
    }
}

// MARK: - Alertes

struct PromptRequest: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var event: FlowEvent
    var deadline: Date
}

struct PromptResponse: Codable, Hashable {
    var action: RuleAction
    /// Règle à appliquer immédiatement dans l'extension (nil = « une seule fois »).
    var rule: FilterRule?
}

// MARK: - Domaines

enum DomainTools {
    private static let twoLevelSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "com.au", "net.au", "org.au", "co.jp", "ne.jp",
        "com.br", "co.nz", "co.za", "com.cn", "com.tr", "com.mx", "co.in", "gouv.fr", "asso.fr",
        "co.kr", "com.sg", "com.hk", "com.tw", "com.ar", "co.il",
    ]

    /// Domaine « racine » approximatif : `audio-ak.spotifycdn.com` → `spotifycdn.com`.
    static func registrableDomain(_ host: String) -> String {
        let labels = host.lowercased().split(separator: ".").map(String.init)
        guard labels.count > 2 else { return host.lowercased() }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        if twoLevelSuffixes.contains(lastTwo), labels.count >= 3 {
            return labels.suffix(3).joined(separator: ".")
        }
        return lastTwo
    }

    static func isIPAddress(_ s: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return s.withCString { inet_pton(AF_INET, $0, &v4) == 1 || inet_pton(AF_INET6, $0, &v6) == 1 }
    }
}

// MARK: - Codage JSON

enum VigieCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    static func encode<T: Encodable>(_ value: T) -> Data? { try? encoder.encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) -> T? { try? decoder.decode(type, from: data) }
}

// MARK: - Protocoles XPC

/// Exposé par l'extension, appelé par l'app.
@objc(VigieProviderXPC)
protocol ProviderXPC {
    /// L'app s'annonce : l'extension pourra lui envoyer les événements et les alertes.
    func register(_ reply: @escaping (Bool) -> Void)
    /// `FilterConfiguration` encodée en JSON.
    func updateConfiguration(_ data: Data, reply: @escaping (Bool) -> Void)
}

/// Exposé par l'app, appelé par l'extension.
@objc(VigieAppXPC)
protocol AppXPC {
    /// Lot de `[FlowEvent]` encodé en JSON.
    func receiveEvents(_ data: Data)
    /// `PromptRequest` encodé ; la réponse est un `PromptResponse` encodé (nil = bloquer).
    func prompt(_ data: Data, reply: @escaping (Data?) -> Void)
}
