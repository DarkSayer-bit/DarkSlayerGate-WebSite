import Foundation
import os.log

/// Écoute le service Mach de l'extension. L'app Vigie s'y connecte, s'enregistre,
/// puis reçoit les événements de connexion et les demandes d'autorisation.
final class IPCServer: NSObject {
    static let shared = IPCServer()

    private let queue = DispatchQueue(label: "com.vigie.filter.ipc")
    private let log = Logger(subsystem: "com.vigie.filter", category: "ipc")
    private var listener: NSXPCListener?
    private var appConnection: NSXPCConnection?

    private var pendingEvents: [FlowEvent] = []
    private var flushTimer: DispatchSourceTimer?

    func start() {
        let listener = NSXPCListener(machServiceName: VigieConstants.machServiceName)
        listener.delegate = self
        listener.resume()
        self.listener = listener
        log.info("Écoute sur \(VigieConstants.machServiceName, privacy: .public)")

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.flush() }
        timer.resume()
        flushTimer = timer
    }

    var isAppConnected: Bool {
        queue.sync { appConnection != nil }
    }

    // MARK: Envoi vers l'app

    func send(_ event: FlowEvent) {
        queue.async {
            guard self.appConnection != nil else { return }
            self.pendingEvents.append(event)
            if self.pendingEvents.count > 2000 {
                self.pendingEvents.removeFirst(self.pendingEvents.count - 2000)
            }
        }
    }

    private func flush() {
        guard !pendingEvents.isEmpty, let connection = appConnection else { return }
        let batch = pendingEvents
        pendingEvents.removeAll()
        guard let data = VigieCoding.encode(batch) else { return }
        let proxy = connection.remoteObjectProxyWithErrorHandler { [weak self] error in
            self?.log.error("Envoi des événements impossible : \(error.localizedDescription)")
        } as? AppXPC
        proxy?.receiveEvents(data)
    }

    /// Demande une décision à l'app. Renvoie `false` si aucune app n'est connectée.
    func prompt(_ request: PromptRequest, completion: @escaping (PromptResponse?) -> Void) -> Bool {
        var connection: NSXPCConnection?
        queue.sync { connection = appConnection }
        guard let connection, let data = VigieCoding.encode(request) else { return false }

        let proxy = connection.remoteObjectProxyWithErrorHandler { error in
            completion(nil)
        } as? AppXPC
        guard let proxy else { return false }
        proxy.prompt(data) { reply in
            completion(reply.flatMap { VigieCoding.decode(PromptResponse.self, $0) })
        }
        return true
    }
}

// MARK: - NSXPCListenerDelegate

extension IPCServer: NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        // N'accepte que l'app Vigie (vérification par identifiant de signature).
        newConnection.setCodeSigningRequirement("identifier \"\(VigieConstants.appBundleIdentifier)\"")

        newConnection.exportedInterface = NSXPCInterface(with: ProviderXPC.self)
        newConnection.exportedObject = self
        newConnection.remoteObjectInterface = NSXPCInterface(with: AppXPC.self)

        newConnection.invalidationHandler = { [weak self, weak newConnection] in
            self?.drop(newConnection)
        }
        newConnection.interruptionHandler = { [weak self, weak newConnection] in
            self?.drop(newConnection)
        }
        newConnection.resume()
        return true
    }

    private func drop(_ connection: NSXPCConnection?) {
        queue.async {
            if let connection, self.appConnection === connection {
                self.appConnection = nil
                self.pendingEvents.removeAll()
                self.log.info("L'app Vigie s'est déconnectée")
            }
        }
    }
}

// MARK: - ProviderXPC

extension IPCServer: ProviderXPC {
    func register(_ reply: @escaping (Bool) -> Void) {
        guard let connection = NSXPCConnection.current() else {
            reply(false)
            return
        }
        queue.async {
            self.appConnection = connection
            self.log.info("L'app Vigie est connectée")
            reply(true)
        }
    }

    func updateConfiguration(_ data: Data, reply: @escaping (Bool) -> Void) {
        guard let config = VigieCoding.decode(FilterConfiguration.self, data) else {
            reply(false)
            return
        }
        RuleEngine.shared.apply(config)
        reply(true)
    }
}
