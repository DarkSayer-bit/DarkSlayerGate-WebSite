import AppKit
import Foundation
import Observation
import SwiftData

/// Une connexion affichée dans « Connexions en direct ».
struct LiveConnection: Identifiable, Hashable {
    var id: UUID
    var appKey: String
    var app: AppInfo
    var pid: Int32
    var hostname: String?
    var remoteAddress: String?
    var remotePort: String?
    var transport: String
    var outbound: Bool
    var verdict: Verdict
    var ruleID: UUID?
    var startedAt: Date
    var closedAt: Date?
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
    /// Octets échangés à chaque seconde (pour la mini-courbe « Activité »).
    var activity: [Double] = []
    var lastSampleBytes: UInt64 = 0
    /// Première fois que cette app contacte cette destination pendant la session.
    var isNew: Bool = false

    var destination: String { hostname ?? remoteAddress ?? "?" }
    var isActive: Bool { closedAt == nil }
    var totalBytes: UInt64 { bytesIn + bytesOut }
}

enum ConnectionFilter: String, CaseIterable, Identifiable {
    case all = "Toutes"
    case allowed = "Autorisées"
    case blocked = "Bloquées"
    case new = "Nouvelles"
    var id: String { rawValue }
}

enum SidebarSection: String, Hashable, CaseIterable {
    case live, apps, map, graph, stats, rules, blocked, history, settings
}

/// État global de l'app : connexions en direct, règles, profil, débit.
@MainActor
@Observable
final class AppModel {
    // MARK: État affiché
    var section: SidebarSection = .live
    var filter: ConnectionFilter = .all
    var searchText = ""
    var selection: UUID?
    var showInspector = true

    private(set) var connections: [UUID: LiveConnection] = [:]
    private(set) var rateIn: Double = 0
    private(set) var rateOut: Double = 0
    private(set) var blockedToday = 0
    private(set) var bytesToday: [String: UInt64] = [:]
    /// Débit total par app, sur les 5 dernières minutes (1 point / 5 s).
    private(set) var appTraffic: [String: [Double]] = [:]
    private(set) var isProviderConnected = false

    var configuration = FilterConfiguration() {
        didSet { saveSettings(); pushConfiguration() }
    }

    let extensionManager = ExtensionManager()
    let alerts = AlertCenter()

    @ObservationIgnored private var seenPairs: Set<String> = []
    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var tickCount = 0
    @ObservationIgnored private var secondIn: UInt64 = 0
    @ObservationIgnored private var secondOut: UInt64 = 0
    @ObservationIgnored private var bucketBytes: [String: UInt64] = [:]
    @ObservationIgnored private var todayStart = Calendar.current.startOfDay(for: Date())

    var context: ModelContext { Persistence.container.mainContext }

    init() {
        loadSettings()
        alerts.model = self

        let client = ProviderClient.shared
        client.configurationProvider = { [weak self] in self?.effectiveConfiguration() ?? FilterConfiguration() }
        client.onEvents = { [weak self] events in self?.ingest(events) }
        client.onConnectionChange = { [weak self] connected in self?.isProviderConnected = connected }
        client.onPrompt = { [weak self] request, reply in
            guard let self else { reply(nil); return }
            self.alerts.present(request, reply: reply)
        }
        extensionManager.onFilterReady = { ProviderClient.shared.connect() }

        tickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    @ObservationIgnored private var started = false

    func start() {
        guard !started else { return }
        started = true
        extensionManager.bootstrap()
        ProviderClient.shared.connect()
    }

    // MARK: Liste filtrée

    var visibleConnections: [LiveConnection] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return connections.values
            .filter { c in
                switch filter {
                case .all: return true
                case .allowed: return c.verdict == .allowed
                case .blocked: return c.verdict == .blocked
                case .new: return c.isNew || c.verdict == .pending
                }
            }
            .filter { c in
                query.isEmpty
                    || c.app.name.lowercased().contains(query)
                    || c.destination.lowercased().contains(query)
                    || (c.remoteAddress ?? "").contains(query)
            }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive { return lhs.isActive }
                return lhs.startedAt > rhs.startedAt
            }
    }

    var activeCount: Int { connections.values.filter(\.isActive).count }

    var selectedConnection: LiveConnection? { selection.flatMap { connections[$0] } }

    func connectionsOf(app key: String) -> [LiveConnection] {
        connections.values.filter { $0.appKey == key }
    }

    // MARK: Événements de l'extension

    private func ingest(_ events: [FlowEvent]) {
        for event in events {
            switch event.kind {
            case .opened:
                let app = AppInfoCache.shared.info(for: event)
                let pair = event.appKey + "|" + event.destination
                let isNew = !seenPairs.contains(pair)
                seenPairs.insert(pair)
                connections[event.id] = LiveConnection(
                    id: event.id, appKey: event.appKey, app: app, pid: event.pid,
                    hostname: event.hostname, remoteAddress: event.remoteAddress,
                    remotePort: event.remotePort, transport: event.transport, outbound: event.outbound,
                    verdict: event.verdict, ruleID: event.ruleID, startedAt: event.date, isNew: isNew)
                if event.verdict == .blocked {
                    recordBlocked(event.id)
                }

            case .decided:
                guard var c = connections[event.id] else { continue }
                c.verdict = event.verdict
                c.ruleID = event.ruleID
                connections[event.id] = c
                if event.verdict == .blocked {
                    recordBlocked(event.id)
                }

            case .statistics, .closed:
                guard var c = connections[event.id] else { continue }
                let deltaIn = event.bytesIn > c.bytesIn ? event.bytesIn - c.bytesIn : 0
                let deltaOut = event.bytesOut > c.bytesOut ? event.bytesOut - c.bytesOut : 0
                c.bytesIn = max(c.bytesIn, event.bytesIn)
                c.bytesOut = max(c.bytesOut, event.bytesOut)
                secondIn += deltaIn
                secondOut += deltaOut
                bytesToday[c.appKey, default: 0] += deltaIn + deltaOut
                bucketBytes[c.appKey, default: 0] += deltaIn + deltaOut
                if event.kind == .closed {
                    c.closedAt = event.date
                    context.insert(HistoryEntry(connection: c))
                }
                connections[event.id] = c
            }
        }
    }

    private func recordBlocked(_ id: UUID) {
        blockedToday += 1
        if let c = connections[id] {
            context.insert(HistoryEntry(connection: c))
        }
    }

    /// Chaque seconde : débit, mini-courbes, nettoyage des connexions fermées.
    private func tick() {
        rateIn = Double(secondIn)
        rateOut = Double(secondOut)
        secondIn = 0
        secondOut = 0
        tickCount += 1

        let now = Date()
        if now >= todayStart.addingTimeInterval(86_400) {
            todayStart = Calendar.current.startOfDay(for: now)
            blockedToday = 0
            bytesToday = [:]
        }

        var updated = connections
        for (id, var c) in connections {
            let delta = c.totalBytes >= c.lastSampleBytes ? c.totalBytes - c.lastSampleBytes : 0
            c.lastSampleBytes = c.totalBytes
            c.activity.append(Double(delta))
            if c.activity.count > 24 { c.activity.removeFirst(c.activity.count - 24) }
            // Les connexions fermées restent visibles 30 s (60 s si bloquées).
            if let closed = c.closedAt, now.timeIntervalSince(closed) > 30 {
                updated[id] = nil
            } else if c.verdict == .blocked, now.timeIntervalSince(c.startedAt) > 60 {
                updated[id] = nil
            } else {
                updated[id] = c
            }
        }
        if updated.count > 600 {
            let oldest = updated.values.filter { !$0.isActive }.sorted { $0.startedAt < $1.startedAt }
            for c in oldest.prefix(updated.count - 600) { updated[c.id] = nil }
        }
        connections = updated
        if let selection, connections[selection] == nil { self.selection = nil }

        if tickCount % 5 == 0 {
            var traffic = appTraffic
            let keys = Set(traffic.keys).union(bucketBytes.keys)
            for key in keys {
                var series = traffic[key] ?? []
                series.append(Double(bucketBytes[key] ?? 0))
                if series.count > 60 { series.removeFirst(series.count - 60) }
                traffic[key] = series
            }
            appTraffic = traffic
            bucketBytes = [:]
        }
        if tickCount % 30 == 0 {
            try? context.save()
        }
    }

    // MARK: Règles

    func addRule(_ rule: FilterRule, appName: String?) {
        context.insert(RuleRecord(rule: rule, appName: appName))
        try? context.save()
        pushConfiguration()
    }

    func deleteRule(_ record: RuleRecord) {
        context.delete(record)
        try? context.save()
        pushConfiguration()
    }

    func rulesDidChange() {
        try? context.save()
        pushConfiguration()
    }

    /// Règle « toute l'app » actuelle (Personnalisée = aucune).
    func appWideAction(for appKey: String) -> RuleAction? {
        appWideRecords(for: appKey).first?.action
    }

    func setAppWideAction(_ action: RuleAction?, for app: AppInfo) {
        for record in appWideRecords(for: app.key) { context.delete(record) }
        if let action {
            let rule = FilterRule(appKey: app.key, scope: .wholeApp, host: nil, action: action,
                                  profile: configuration.activeProfile)
            context.insert(RuleRecord(rule: rule, appName: app.name))
        }
        try? context.save()
        pushConfiguration()
    }

    private func appWideRecords(for appKey: String) -> [RuleRecord] {
        let profile = configuration.activeProfile
        let records = (try? context.fetch(FetchDescriptor<RuleRecord>())) ?? []
        return records.filter {
            $0.appKey == appKey && $0.scope == .wholeApp
                && ($0.profile == profile || $0.profile == VigieConstants.allProfiles)
        }
    }

    /// Décision qu'appliquerait le filtre aujourd'hui pour cette app et cette destination.
    func decision(appKey: String, hostname: String?, address: String?) -> RuleDecision {
        RuleEvaluator.evaluate(rules: allRules(), profile: configuration.activeProfile,
                               appKey: appKey, hostname: hostname, address: address)
    }

    func allRules() -> [FilterRule] {
        ((try? context.fetch(FetchDescriptor<RuleRecord>())) ?? []).map(\.filterRule)
    }

    func effectiveConfiguration() -> FilterConfiguration {
        var config = configuration
        config.rules = allRules()
        return config
    }

    func pushConfiguration() {
        ProviderClient.shared.push(effectiveConfiguration())
    }

    // MARK: Réglages (UserDefaults)

    private func loadSettings() {
        let defaults = UserDefaults.standard
        var config = FilterConfiguration()
        if let raw = defaults.string(forKey: "unknownPolicy"), let policy = UnknownPolicy(rawValue: raw) {
            config.unknownPolicy = policy
        }
        if let profile = defaults.string(forKey: "activeProfile") { config.activeProfile = profile }
        if defaults.object(forKey: "filteringEnabled") != nil {
            config.filteringEnabled = defaults.bool(forKey: "filteringEnabled")
        }
        configuration = config
    }

    private func saveSettings() {
        let defaults = UserDefaults.standard
        defaults.set(configuration.unknownPolicy.rawValue, forKey: "unknownPolicy")
        defaults.set(configuration.activeProfile, forKey: "activeProfile")
        defaults.set(configuration.filteringEnabled, forKey: "filteringEnabled")
    }
}
