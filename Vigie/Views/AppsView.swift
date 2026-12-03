import SwiftUI

/// Applications ayant des connexions en cours, avec leur trafic du jour.
struct AppsView: View {
    @Environment(AppModel.self) private var model

    private struct AppRow: Identifiable {
        var app: AppInfo
        var active: Int
        var blocked: Int
        var destinations: Int
        var today: UInt64
        var activity: [Double]
        var id: String { app.key }
    }

    private var rows: [AppRow] {
        let grouped = Dictionary(grouping: model.connections.values, by: \.appKey)
        return grouped.compactMap { key, list -> AppRow? in
            guard let first = list.first else { return nil }
            return AppRow(app: first.app,
                          active: list.filter(\.isActive).count,
                          blocked: list.filter { $0.verdict == .blocked }.count,
                          destinations: Set(list.map(\.destination)).count,
                          today: model.bytesToday[key] ?? 0,
                          activity: model.appTraffic[key] ?? [])
        }
        .sorted { $0.today > $1.today }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Applications").font(.system(size: 15, weight: .bold))
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            Divider()

            Table(rows) {
                TableColumn("Application") { r in
                    HStack(spacing: 8) {
                        AppIconView(app: r.app)
                        Text(r.app.name)
                    }
                }
                TableColumn("Connexions") { r in Text("\(r.active)") }.width(90)
                TableColumn("Serveurs") { r in Text("\(r.destinations)") }.width(80)
                TableColumn("Bloquées") { r in
                    Text("\(r.blocked)").foregroundStyle(r.blocked > 0 ? Theme.block : Theme.dim)
                }
                .width(80)
                TableColumn("Aujourd'hui") { r in Text(Format.bytes(r.today)).font(.vigieMono) }.width(100)
                TableColumn("Activité") { r in
                    Sparkline(values: r.activity).frame(width: 100, height: 16)
                }
                .width(120)
                TableColumn("Règle") { r in
                    Menu(label(for: model.appWideAction(for: r.app.key))) {
                        Button("Personnalisée") { model.setAppWideAction(nil, for: r.app) }
                        Button("Tout autoriser") { model.setAppWideAction(.allow, for: r.app) }
                        Button("Tout bloquer") { model.setAppWideAction(.block, for: r.app) }
                    }
                    .fixedSize()
                }
                .width(140)
            }
        }
    }

    private func label(for action: RuleAction?) -> String {
        switch action {
        case .allow?: return "Tout autoriser"
        case .block?: return "Tout bloquer"
        case nil: return "Personnalisée"
        }
    }
}
