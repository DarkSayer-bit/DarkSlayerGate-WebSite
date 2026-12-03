import SwiftUI

/// Alerte « X veut se connecter à Y » : Autoriser / Bloquer.
struct ConnectionAlertView: View {
    let alert: PendingAlert
    let pendingCount: Int
    let initialProfile: String
    let onDecision: (RuleAction, RuleScope, DecisionDuration, String) -> Void

    @State private var scope: RuleScope = .domain
    @State private var duration: DecisionDuration = .forever
    @State private var profile: String = VigieConstants.allProfiles

    private var event: FlowEvent { alert.request.event }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            detailsCard.padding(.top, 20)

            Text("APPLIQUER LA DÉCISION À")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.dim)
                .padding(.top, 18)
            scopePicker.padding(.top, 8)

            HStack {
                Text("Durée").foregroundStyle(Theme.dim)
                Spacer()
                Picker("", selection: $duration) {
                    ForEach(DecisionDuration.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 230)
            }
            .padding(.top, 14)

            HStack {
                Text("Profil").foregroundStyle(Theme.dim)
                Spacer()
                Picker("", selection: $profile) {
                    Text("Tous les profils").tag(VigieConstants.allProfiles)
                    ForEach(VigieConstants.defaultProfiles, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .labelsHidden()
                .frame(width: 230)
                .disabled(duration == .once)
            }
            .padding(.top, 6)

            Spacer(minLength: 20)
            footer
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 26)
        .frame(width: 500, height: 560)
        .background(Theme.alertBackground)
        .foregroundStyle(Theme.text)
        .onAppear { profile = initialProfile }
    }

    // MARK: Sous-vues

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                AppIconView(app: alert.app, size: 56)
                Text("!")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.window)
                    .frame(width: 24, height: 24)
                    .background(Theme.pending, in: Circle())
                    .overlay(Circle().stroke(Theme.alertBackground, lineWidth: 2))
                    .offset(x: 6, y: 6)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(event.outbound ? "Nouvelle connexion sortante" : "Nouvelle connexion entrante")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.pending)
                (Text("« \(alert.app.name) » veut se connecter à ")
                    + Text(event.destination).foregroundColor(Theme.accent))
                    .font(.system(size: 18, weight: .bold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var detailsCard: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 7) {
            row("Adresse", "\(event.remoteAddress ?? "?") : \(event.remotePort ?? "?") (\(event.transport))", mono: true)
            row("Domaine", event.hostname ?? "inconnu (connexion directe à une IP)")
            row("Application", (alert.app.bundlePath ?? "?") + (alert.app.isSigned ? " · signé ✓" : " · non signé"))
            row("Identifiant", alert.app.signingIdentifier ?? "–", mono: true)
            row("Processus", "\(alert.app.name) (PID \(event.pid))", mono: true)
        }
        .font(.system(size: 12.5))
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ label: String, _ value: String, mono: Bool = false) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.dim).frame(width: 90, alignment: .leading)
            Text(value)
                .font(mono ? .vigieMono : .system(size: 12.5))
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    private var scopePicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            radio(.domain) { Text("Ce domaine uniquement") }
            if let host = event.hostname {
                radio(.domainAndSubdomains) {
                    HStack(spacing: 6) {
                        Text("Tous les sous-domaines de")
                        Text("*." + DomainTools.registrableDomain(host)).font(.vigieMono).foregroundStyle(Theme.mono)
                    }
                }
            }
            radio(.wholeApp) { Text("Toutes les connexions de cette app") }
        }
    }

    private func radio<Label: View>(_ value: RuleScope, @ViewBuilder label: () -> Label) -> some View {
        Button {
            scope = value
        } label: {
            HStack(spacing: 9) {
                Circle()
                    .strokeBorder(scope == value ? Theme.accent : Color(hex: 0x5B5D66),
                                  lineWidth: scope == value ? 5 : 1.5)
                    .frame(width: 16, height: 16)
                label()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = max(0, Int(alert.request.deadline.timeIntervalSince(context.date).rounded()))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bloqué par défaut dans \(remaining) s")
                    if pendingCount > 1 {
                        Text("\(pendingCount - 1) autre(s) alerte(s) en attente")
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.dim)
            }
            Spacer()
            Button {
                onDecision(.block, scope, duration, profile)
            } label: {
                Text("Bloquer")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.block)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 9)
                    .background(Theme.block.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)

            Button {
                onDecision(.allow, scope, duration, profile)
            } label: {
                Text("Autoriser")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.window)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 9)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
    }
}
