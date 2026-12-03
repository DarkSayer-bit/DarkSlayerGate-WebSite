import Foundation
import NetworkExtension
import Security

/// Transforme un `NEFilterSocketFlow` en `FlowEvent` : application source
/// (via sa signature de code), domaine, IP, port, protocole.
enum FlowDescriber {
    private struct CodeInfo {
        var path: String?
        var signingIdentifier: String?
        var isSigned: Bool
    }

    private static let cacheLock = NSLock()
    private static var cache: [Data: CodeInfo] = [:]

    static func describe(_ flow: NEFilterSocketFlow) -> FlowEvent {
        var event = FlowEvent(id: flow.identifier, kind: .opened, date: Date())

        if let token = flow.sourceAppAuditToken {
            event.pid = pid(from: token)
            let info = codeInfo(for: token)
            event.processPath = info.path
            event.signingIdentifier = info.signingIdentifier
            event.isSigned = info.isSigned
        }

        if let endpoint = flow.remoteEndpoint as? NWHostEndpoint {
            event.remoteAddress = endpoint.hostname
            event.remotePort = endpoint.port
        }
        if let host = flow.remoteHostname, !host.isEmpty, !DomainTools.isIPAddress(host) {
            event.hostname = host.lowercased()
        }

        switch flow.socketProtocol {
        case IPPROTO_TCP: event.transport = "TCP"
        case IPPROTO_UDP: event.transport = "UDP"
        case IPPROTO_ICMP, IPPROTO_ICMPV6: event.transport = "ICMP"
        default: event.transport = "IP/\(flow.socketProtocol)"
        }
        event.outbound = flow.direction != .inbound
        return event
    }

    static func isLoopback(_ address: String?) -> Bool {
        guard let address else { return false }
        return address.hasPrefix("127.") || address == "::1" || address == "localhost"
    }

    /// Le PID est le 6e mot de 32 bits du jeton d'audit.
    private static func pid(from token: Data) -> Int32 {
        guard token.count >= 24 else { return 0 }
        return token.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 20, as: Int32.self) }
    }

    private static func codeInfo(for token: Data) -> CodeInfo {
        cacheLock.lock()
        if let cached = cache[token] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        var info = CodeInfo(path: nil, signingIdentifier: nil, isSigned: false)
        var code: SecCode?
        let attributes = [kSecGuestAttributeAudit: token] as CFDictionary
        if SecCodeCopyGuestWithAttributes(nil, attributes, SecCSFlags(), &code) == errSecSuccess, let code {
            var staticCode: SecStaticCode?
            if SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode {
                var url: CFURL?
                if SecCodeCopyPath(staticCode, SecCSFlags(), &url) == errSecSuccess, let url {
                    info.path = (url as URL).path
                }
                var signing: CFDictionary?
                if SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &signing) == errSecSuccess,
                   let dict = signing as? [String: Any] {
                    info.signingIdentifier = dict[kSecCodeInfoIdentifier as String] as? String
                }
            }
            info.isSigned = SecCodeCheckValidity(code, SecCSFlags(), nil) == errSecSuccess
        }

        cacheLock.lock()
        if cache.count > 1000 { cache.removeAll() }
        cache[token] = info
        cacheLock.unlock()
        return info
    }
}
