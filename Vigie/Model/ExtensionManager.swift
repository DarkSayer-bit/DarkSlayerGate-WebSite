import Foundation
import NetworkExtension
import Observation
import SystemExtensions
import os.log

/// Installe (active) l'extension système puis active le filtre réseau.
@Observable
final class ExtensionManager: NSObject {
    enum State: Equatable {
        case unknown
        case notInstalled
        case activating
        case needsApproval
        case installed
        case failed(String)
    }

    private(set) var state: State = .unknown
    private(set) var filterEnabled = false
    private(set) var lastError: String?

    /// Appelé quand le filtre devient actif (pour lancer la connexion XPC).
    @ObservationIgnored var onFilterReady: (() -> Void)?
    @ObservationIgnored private let log = Logger(subsystem: "com.vigie.app", category: "extension")
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var pendingDeactivation = false

    override init() {
        super.init()
        observer = NotificationCenter.default.addObserver(
            forName: .NEFilterConfigurationDidChange, object: NEFilterManager.shared(), queue: .main
        ) { [weak self] _ in
            self?.refreshFilterState()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Au lancement : relit l'état du filtre et réactive l'extension (sans effet si déjà active).
    func bootstrap() {
        NEFilterManager.shared().loadFromPreferences { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshFilterState()
                if NEFilterManager.shared().providerConfiguration != nil {
                    // Une configuration existe : l'extension a déjà été installée.
                    self.activateExtension()
                } else {
                    self.state = .notInstalled
                }
            }
        }
    }

    func activateExtension() {
        state = .activating
        pendingDeactivation = false
        lastError = nil
        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: VigieConstants.filterBundleIdentifier, queue: .main)
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func deactivateExtension() {
        disableFilter()
        pendingDeactivation = true
        let request = OSSystemExtensionRequest.deactivationRequest(
            forExtensionWithIdentifier: VigieConstants.filterBundleIdentifier, queue: .main)
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func enableFilter() {
        let manager = NEFilterManager.shared()
        manager.loadFromPreferences { [weak self] loadError in
            DispatchQueue.main.async {
                guard let self else { return }
                if let loadError {
                    self.fail("Lecture de la configuration du filtre : \(loadError.localizedDescription)")
                    return
                }
                if manager.providerConfiguration == nil {
                    let configuration = NEFilterProviderConfiguration()
                    configuration.filterSockets = true
                    configuration.filterPackets = false
                    manager.providerConfiguration = configuration
                }
                manager.localizedDescription = "Vigie"
                manager.isEnabled = true
                manager.saveToPreferences { saveError in
                    DispatchQueue.main.async {
                        if let saveError {
                            self.fail("Activation du filtre : \(saveError.localizedDescription)")
                        }
                        self.refreshFilterState()
                    }
                }
            }
        }
    }

    func disableFilter() {
        let manager = NEFilterManager.shared()
        manager.loadFromPreferences { [weak self] _ in
            manager.isEnabled = false
            manager.saveToPreferences { _ in
                DispatchQueue.main.async { self?.refreshFilterState() }
            }
        }
    }

    private func refreshFilterState() {
        let enabled = NEFilterManager.shared().isEnabled
        let changed = enabled != filterEnabled
        filterEnabled = enabled
        if enabled && changed {
            onFilterReady?()
        }
    }

    private func fail(_ message: String) {
        log.error("\(message, privacy: .public)")
        lastError = message
        state = .failed(message)
    }
}

extension ExtensionManager: OSSystemExtensionRequestDelegate {
    func request(_ request: OSSystemExtensionRequest,
                 actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        log.info("Remplacement de l'extension \(existing.bundleShortVersion) → \(ext.bundleShortVersion)")
        return .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        DispatchQueue.main.async {
            self.state = .needsApproval
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        DispatchQueue.main.async {
            if self.pendingDeactivation {
                self.pendingDeactivation = false
                self.state = .notInstalled
                return
            }
            switch result {
            case .completed:
                self.state = .installed
                if !self.filterEnabled {
                    self.enableFilter()
                } else {
                    self.onFilterReady?()
                }
            case .willCompleteAfterReboot:
                self.fail("L'extension sera active après un redémarrage.")
            @unknown default:
                self.state = .installed
            }
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        DispatchQueue.main.async {
            let nsError = error as NSError
            self.fail("Extension système : \(nsError.localizedDescription) (code \(nsError.code))")
        }
    }
}
