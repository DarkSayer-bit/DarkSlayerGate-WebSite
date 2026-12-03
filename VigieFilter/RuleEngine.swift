import Foundation
import os.log

/// Garde la configuration (règles, politique, profil) en mémoire et sur disque,
/// pour que le filtre continue d'appliquer les règles même quand l'app est fermée.
final class RuleEngine {
    static let shared = RuleEngine()

    private let lock = NSLock()
    private var configuration = FilterConfiguration()
    private let log = Logger(subsystem: "com.vigie.filter", category: "rules")

    private var storeURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent("Vigie", isDirectory: true).appendingPathComponent("configuration.json")
    }

    private init() {
        load()
    }

    var current: FilterConfiguration {
        lock.lock(); defer { lock.unlock() }
        return configuration
    }

    func apply(_ newConfiguration: FilterConfiguration) {
        lock.lock()
        configuration = newConfiguration
        lock.unlock()
        save()
        log.info("Configuration reçue : \(newConfiguration.rules.count) règles, politique \(newConfiguration.unknownPolicy.rawValue)")
    }

    /// Ajoute une règle créée depuis une alerte, sans attendre la resynchronisation de l'app.
    func add(_ rule: FilterRule) {
        lock.lock()
        configuration.rules.removeAll { $0.id == rule.id }
        configuration.rules.append(rule)
        lock.unlock()
        save()
    }

    func decide(appKey: String, hostname: String?, address: String?) -> RuleDecision {
        let config = current
        return RuleEvaluator.evaluate(rules: config.rules, profile: config.activeProfile,
                                      appKey: appKey, hostname: hostname, address: address)
    }

    // MARK: Persistance

    private func load() {
        guard let url = storeURL, let data = try? Data(contentsOf: url),
              let config = VigieCoding.decode(FilterConfiguration.self, data) else { return }
        configuration = config
    }

    private func save() {
        guard let url = storeURL, let data = VigieCoding.encode(current) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            log.error("Impossible d'enregistrer la configuration : \(error.localizedDescription)")
        }
    }
}
