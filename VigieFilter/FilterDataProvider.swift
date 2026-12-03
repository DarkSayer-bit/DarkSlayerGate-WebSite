import Foundation
import NetworkExtension
import os.log

/// Le cœur du pare-feu : macOS lui présente chaque nouvelle connexion
/// et il décide de l'autoriser, la bloquer ou la mettre en pause le temps de demander.
final class FilterDataProvider: NEFilterDataProvider {
    private let log = Logger(subsystem: "com.vigie.filter", category: "filter")
    private let prompts = PromptCoordinator()

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        // Aucune règle réseau : toutes les connexions passent par handleNewFlow.
        let settings = NEFilterSettings(rules: [], defaultAction: .filterData)
        apply(settings) { [weak self] error in
            if let error {
                self?.log.error("Démarrage du filtre impossible : \(error.localizedDescription)")
            } else {
                self?.log.info("Filtre démarré")
            }
            completionHandler(error)
        }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        log.info("Filtre arrêté (raison \(reason.rawValue))")
        completionHandler()
    }

    // MARK: Nouvelles connexions

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let socketFlow = flow as? NEFilterSocketFlow else { return .allow() }

        var event = FlowDescriber.describe(socketFlow)
        if FlowDescriber.isLoopback(event.remoteAddress) {
            return .allow()
        }

        // Ne jamais se bloquer soi-même.
        if event.signingIdentifier == VigieConstants.appBundleIdentifier
            || event.signingIdentifier == VigieConstants.filterBundleIdentifier {
            return .allow()
        }

        let config = RuleEngine.shared.current
        guard config.filteringEnabled else {
            event.verdict = .allowed
            IPCServer.shared.send(event)
            return reporting(.allow())
        }

        switch RuleEngine.shared.decide(appKey: event.appKey, hostname: event.hostname, address: event.remoteAddress) {
        case .allow(let ruleID):
            event.verdict = .allowed
            event.ruleID = ruleID
            IPCServer.shared.send(event)
            return reporting(.allow())

        case .block(let ruleID):
            event.verdict = .blocked
            event.ruleID = ruleID
            IPCServer.shared.send(event)
            return .drop()

        case .unknown:
            return handleUnknown(socketFlow, event: event, policy: config.unknownPolicy)
        }
    }

    private func handleUnknown(_ flow: NEFilterSocketFlow, event: FlowEvent, policy: UnknownPolicy) -> NEFilterNewFlowVerdict {
        var event = event

        // Connexions entrantes : on observe sans demander.
        guard event.outbound else {
            event.verdict = .allowed
            IPCServer.shared.send(event)
            return reporting(.allow())
        }

        switch policy {
        case .allow:
            event.verdict = .allowed
            IPCServer.shared.send(event)
            return reporting(.allow())

        case .block:
            event.verdict = .blocked
            IPCServer.shared.send(event)
            return .drop()

        case .ask:
            // Sans app pour répondre, on laisse passer pour ne jamais couper le Mac.
            guard IPCServer.shared.isAppConnected else {
                event.verdict = .allowed
                IPCServer.shared.send(event)
                return reporting(.allow())
            }
            event.verdict = .pending
            IPCServer.shared.send(event)

            let started = prompts.enqueue(event: event) { [weak self] response in
                guard let self else { return }
                var decided = event
                decided.kind = .decided
                decided.date = Date()
                let allow = response?.action == .allow
                decided.verdict = allow ? .allowed : .blocked
                decided.ruleID = response?.rule?.id
                IPCServer.shared.send(decided)
                self.resumeFlow(flow, with: allow ? self.reporting(.allow()) : NEFilterNewFlowVerdict.drop())
            }
            return started ? .pause() : reporting(.allow())
        }
    }

    /// Demande à macOS de nous envoyer les compteurs d'octets de la connexion.
    private func reporting(_ verdict: NEFilterNewFlowVerdict) -> NEFilterNewFlowVerdict {
        verdict.shouldReport = true
        verdict.statisticsReportFrequency = .medium
        return verdict
    }

    // MARK: Statistiques

    override func handleReport(_ report: NEFilterReport) {
        guard let flow = report.flow else { return }
        let kind: FlowEventKind
        switch report.event {
        case .statistics: kind = .statistics
        case .flowClosed: kind = .closed
        default: return
        }
        var event = FlowEvent(id: flow.identifier, kind: kind, date: Date())
        event.bytesIn = UInt64(max(0, report.bytesInboundCount))
        event.bytesOut = UInt64(max(0, report.bytesOutboundCount))
        IPCServer.shared.send(event)
    }
}

// MARK: - Alertes groupées

/// Regroupe les connexions identiques (même app, même destination) en attente de décision :
/// une seule alerte, une seule réponse pour toutes.
final class PromptCoordinator {
    typealias Completion = (PromptResponse?) -> Void

    private let queue = DispatchQueue(label: "com.vigie.filter.prompts")
    private var waiting: [String: [Completion]] = [:]

    /// Renvoie `false` si l'alerte n'a pas pu être envoyée.
    func enqueue(event: FlowEvent, completion: @escaping Completion) -> Bool {
        let key = event.appKey + "|" + event.destination
        var isFirst = false
        queue.sync {
            if waiting[key] != nil {
                waiting[key]?.append(completion)
            } else {
                waiting[key] = [completion]
                isFirst = true
            }
        }
        guard isFirst else { return true }

        let request = PromptRequest(event: event, deadline: Date().addingTimeInterval(VigieConstants.promptTimeout))
        let sent = IPCServer.shared.prompt(request) { [weak self] response in
            self?.finish(key: key, response: response)
        }
        if !sent {
            queue.sync { waiting[key] = nil }
            return false
        }
        // Sans réponse dans le délai : bloqué par défaut.
        queue.asyncAfter(deadline: .now() + VigieConstants.promptTimeout + 1) { [weak self] in
            self?.finishLocked(key: key, response: nil)
        }
        return true
    }

    private func finish(key: String, response: PromptResponse?) {
        queue.async { self.finishLocked(key: key, response: response) }
    }

    /// À appeler sur `queue`.
    private func finishLocked(key: String, response: PromptResponse?) {
        guard let completions = waiting.removeValue(forKey: key) else { return }
        if let rule = response?.rule {
            RuleEngine.shared.add(rule)
        }
        completions.forEach { $0(response) }
    }
}
