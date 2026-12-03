import Foundation
import os.log

/// Connexion XPC de l'app vers l'extension système.
/// Reçoit les événements de connexion et les demandes d'autorisation.
final class ProviderClient: NSObject {
    static let shared = ProviderClient()

    /// Appelés sur la file principale.
    var onEvents: (([FlowEvent]) -> Void)?
    var onPrompt: ((PromptRequest, @escaping (PromptResponse?) -> Void) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?
    /// Configuration à envoyer dès que la connexion est établie.
    var configurationProvider: (() -> FilterConfiguration)?

    private let log = Logger(subsystem: "com.vigie.app", category: "xpc")
    private var connection: NSXPCConnection?
    private var retryWorkItem: DispatchWorkItem?
    private(set) var isConnected = false

    func connect() {
        guard connection == nil else { return }
        retryWorkItem?.cancel()

        let connection = NSXPCConnection(machServiceName: VigieConstants.machServiceName, options: [])
        connection.setCodeSigningRequirement("identifier \"\(VigieConstants.filterBundleIdentifier)\"")
        connection.exportedInterface = NSXPCInterface(with: AppXPC.self)
        connection.exportedObject = self
        connection.remoteObjectInterface = NSXPCInterface(with: ProviderXPC.self)
        connection.invalidationHandler = { [weak self] in self?.handleDisconnect() }
        connection.interruptionHandler = { [weak self] in self?.handleDisconnect() }
        connection.resume()
        self.connection = connection

        let proxy = connection.remoteObjectProxyWithErrorHandler { [weak self] error in
            self?.log.error("Extension injoignable : \(error.localizedDescription)")
            self?.handleDisconnect()
        } as? ProviderXPC

        proxy?.register { [weak self] ok in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isConnected = ok
                self.onConnectionChange?(ok)
                if ok, let config = self.configurationProvider?() {
                    self.push(config)
                }
            }
        }
    }

    func disconnect() {
        retryWorkItem?.cancel()
        connection?.invalidate()
        connection = nil
    }

    func push(_ configuration: FilterConfiguration) {
        guard let connection, let data = VigieCoding.encode(configuration) else { return }
        let proxy = connection.remoteObjectProxyWithErrorHandler { [weak self] error in
            self?.log.error("Envoi de la configuration impossible : \(error.localizedDescription)")
        } as? ProviderXPC
        proxy?.updateConfiguration(data) { _ in }
    }

    private func handleDisconnect() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.connection != nil else { return }
            self.connection?.invalidationHandler = nil
            self.connection?.interruptionHandler = nil
            self.connection?.invalidate()
            self.connection = nil
            if self.isConnected {
                self.isConnected = false
                self.onConnectionChange?(false)
            }
            // Nouvelle tentative dans 3 s (l'extension peut être en cours de démarrage).
            let item = DispatchWorkItem { [weak self] in self?.connect() }
            self.retryWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
        }
    }
}

extension ProviderClient: AppXPC {
    func receiveEvents(_ data: Data) {
        guard let events = VigieCoding.decode([FlowEvent].self, data) else { return }
        DispatchQueue.main.async { self.onEvents?(events) }
    }

    func prompt(_ data: Data, reply: @escaping (Data?) -> Void) {
        guard let request = VigieCoding.decode(PromptRequest.self, data) else {
            reply(nil)
            return
        }
        DispatchQueue.main.async {
            guard let onPrompt = self.onPrompt else {
                reply(nil)
                return
            }
            onPrompt(request) { response in
                reply(response.flatMap { VigieCoding.encode($0) })
            }
        }
    }
}
