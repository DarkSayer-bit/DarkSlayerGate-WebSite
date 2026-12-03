import AppKit
import Foundation
import UniformTypeIdentifiers

/// Nom, icône et chemin d'une application, déduits du chemin de son exécutable.
struct AppInfo: Hashable {
    var key: String
    var name: String
    var bundlePath: String?
    var signingIdentifier: String?
    var isSigned: Bool

    var icon: NSImage {
        AppInfoCache.shared.icon(for: bundlePath)
    }
}

final class AppInfoCache {
    static let shared = AppInfoCache()

    private var infos: [String: AppInfo] = [:]
    private var icons: [String: NSImage] = [:]
    private let genericIcon = NSWorkspace.shared.icon(for: .unixExecutable)

    func info(for event: FlowEvent) -> AppInfo {
        let key = event.appKey
        if let cached = infos[key] { return cached }

        let path = event.processPath
        let bundlePath = path.flatMap(Self.enclosingBundle)
        var name: String
        if let bundlePath, let bundle = Bundle(path: bundlePath) {
            name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
        } else if let path {
            name = URL(fileURLWithPath: path).lastPathComponent
        } else if let id = event.signingIdentifier {
            name = id.split(separator: ".").last.map(String.init) ?? id
        } else {
            name = "Processus \(event.pid)"
        }
        if name.isEmpty { name = key }

        let info = AppInfo(key: key, name: name, bundlePath: bundlePath ?? path,
                           signingIdentifier: event.signingIdentifier, isSigned: event.isSigned)
        infos[key] = info
        return info
    }

    func icon(for path: String?) -> NSImage {
        guard let path else { return genericIcon }
        if let icon = icons[path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icons[path] = icon
        return icon
    }

    /// `/Applications/Slack.app/Contents/Frameworks/…/Slack Helper` → `/Applications/Slack.app`
    /// (le premier paquet .app du chemin, pour regrouper les « Helper » sous leur app).
    static func enclosingBundle(of path: String) -> String? {
        var components: [String] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: false) {
            components.append(String(part))
            if part.hasSuffix(".app") {
                return components.joined(separator: "/")
            }
        }
        return nil
    }
}
