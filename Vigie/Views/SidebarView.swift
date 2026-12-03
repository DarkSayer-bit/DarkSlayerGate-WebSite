import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Query private var rules: [RuleRecord]

    var body: some View {
        @Bindable var model = model
        let selection = Binding<SidebarSection?>(
            get: { model.section },
            set: { if let value = $0 { model.section = value } }
        )

        List(selection: selection) {
            Section("Surveillance") {
                row(.live, "Connexions en direct", "dot.radiowaves.left.and.right", count: model.activeCount)
                row(.apps, "Applications", "square.grid.2x2", count: appCount)
                row(.map, "Carte du monde", "globe.europe.africa")
                row(.graph, "Graphe des liens", "point.3.connected.trianglepath.dotted")
                row(.stats, "Statistiques", "chart.bar.xaxis")
            }
            Section("Contrôle") {
                row(.rules, "Règles", "list.bullet", count: rules.count)
                row(.blocked, "Bloquées", "nosign", count: model.blockedToday, countColor: Theme.block)
                row(.history, "Historique", "clock")
                row(.settings, "Réglages", "gearshape")
            }
            Section("Profils") {
                ForEach(VigieConstants.defaultProfiles, id: \.self) { profile in
                    Button {
                        model.configuration.activeProfile = profile
                    } label: {
                        HStack(spacing: 9) {
                            Circle().fill(Theme.profileColor(profile)).frame(width: 8, height: 8)
                            Text(profile).foregroundStyle(Theme.text)
                            Spacer()
                            if model.configuration.activeProfile == profile {
                                Text("actif").font(.system(size: 11)).foregroundStyle(Theme.dim)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            Card {
                Text("Filtrage").font(.system(size: 11)).foregroundStyle(Theme.dim)
                HStack {
                    Text(model.configuration.filteringEnabled ? "Actif" : "Suspendu")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Toggle("", isOn: $model.configuration.filteringEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(Theme.allow)
                }
            }
            .padding(12)
        }
    }

    private var appCount: Int {
        Set(model.connections.values.map(\.appKey)).count
    }

    private func row(_ section: SidebarSection, _ title: String, _ icon: String,
                     count: Int? = nil, countColor: Color = Theme.dim) -> some View {
        HStack {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon).foregroundStyle(Theme.accent)
            }
            Spacer()
            if let count, count > 0 {
                Text("\(count)").font(.system(size: 11)).foregroundStyle(countColor)
            }
        }
        .tag(section)
    }
}
