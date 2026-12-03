import AppKit
import Observation
import SwiftUI

/// Durées proposées dans l'alerte.
enum DecisionDuration: String, CaseIterable, Identifiable {
    case once = "Cette fois seulement"
    case hour = "Pendant 1 heure"
    case today = "Jusqu'à ce soir"
    case forever = "Toujours (créer une règle)"
    var id: String { rawValue }

    func expiry(from now: Date = Date()) -> Date? {
        switch self {
        case .once, .forever: return nil
        case .hour: return now.addingTimeInterval(3600)
        case .today:
            let start = Calendar.current.startOfDay(for: now)
            return Calendar.current.date(byAdding: .day, value: 1, to: start)
        }
    }
}

/// Une alerte en attente de réponse.
struct PendingAlert: Identifiable {
    var request: PromptRequest
    var app: AppInfo
    var reply: (PromptResponse?) -> Void
    var id: UUID { request.id }
}

/// File d'alertes « Autoriser / Bloquer » affichées dans un panneau flottant.
@MainActor
@Observable
final class AlertCenter {
    private(set) var queue: [PendingAlert] = []
    var current: PendingAlert? { queue.first }

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var panel: NSPanel?

    func present(_ request: PromptRequest, reply: @escaping (PromptResponse?) -> Void) {
        let app = AppInfoCache.shared.info(for: request.event)
        queue.append(PendingAlert(request: request, app: app, reply: reply))
        showPanel()
        // L'extension bloque d'elle-même à l'échéance ; on retire l'alerte un peu avant.
        let delay = max(1, request.deadline.timeIntervalSinceNow - 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                self?.respond(to: request.id, action: .block, scope: .domain, duration: .once,
                              profile: VigieConstants.allProfiles)
            }
        }
    }

    func respond(to id: UUID, action: RuleAction, scope: RuleScope, duration: DecisionDuration, profile: String) {
        guard let index = queue.firstIndex(where: { $0.id == id }) else { return }
        let alert = queue.remove(at: index)
        let event = alert.request.event

        var rule: FilterRule?
        if duration != .once {
            var host: String?
            switch scope {
            case .domain: host = event.destination
            case .domainAndSubdomains: host = event.hostname.map(DomainTools.registrableDomain) ?? event.destination
            case .wholeApp: host = nil
            }
            let newRule = FilterRule(appKey: event.appKey, scope: scope, host: host, action: action,
                                     profile: profile, expires: duration.expiry())
            rule = newRule
            model?.addRule(newRule, appName: alert.app.name)
        }
        alert.reply(PromptResponse(action: action, rule: rule))

        if queue.isEmpty {
            panel?.orderOut(nil)
        }
    }

    private func showPanel() {
        if panel == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 500, height: 560),
                                styleMask: [.titled, .closable, .fullSizeContentView],
                                backing: .buffered, defer: false)
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.level = .floating
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.appearance = NSAppearance(named: .darkAqua)
            panel.backgroundColor = NSColor(Theme.alertBackground)
            panel.contentViewController = NSHostingController(rootView: AlertHostView(center: self))
            self.panel = panel
        }
        guard let panel else { return }
        if !panel.isVisible { panel.center() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Affiche l'alerte en tête de file.
struct AlertHostView: View {
    let center: AlertCenter

    var body: some View {
        Group {
            if let alert = center.current {
                ConnectionAlertView(alert: alert, pendingCount: center.queue.count,
                                    initialProfile: center.model?.configuration.activeProfile ?? VigieConstants.allProfiles) { action, scope, duration, profile in
                    center.respond(to: alert.id, action: action, scope: scope, duration: duration, profile: profile)
                }
                .id(alert.id)
            } else {
                Color.clear.frame(width: 500, height: 200)
            }
        }
        .preferredColorScheme(.dark)
    }
}
