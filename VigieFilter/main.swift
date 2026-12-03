import Foundation
import NetworkExtension

// Point d'entrée de l'extension système.
autoreleasepool {
    NEProvider.startSystemExtensionMode()
    IPCServer.shared.start()
}

dispatchMain()
