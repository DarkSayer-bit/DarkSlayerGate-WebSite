import SwiftData
import SwiftUI

/// Historique des connexions terminées (ou seulement les bloquées).
struct HistoryView: View {
    let onlyBlocked: Bool

    @Environment(AppModel.self) private var model
    @Query(HistoryView.descriptor) private var entries: [HistoryEntry]
    @State private var showingClearConfirmation = false

    static var descriptor: FetchDescriptor<HistoryEntry> {
        var d = FetchDescriptor<HistoryEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 2000
        return d
    }

    private var rows: [HistoryEntry] {
        onlyBlocked ? entries.filter { $0.verdict == .blocked } : entries
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(onlyBlocked ? "Connexions bloquées" : "Historique").font(.system(size: 15, weight: .bold))
                Text("\(rows.count)").foregroundStyle(Theme.dim)
                Spacer()
                if !onlyBlocked {
                    Button("Effacer l'historique…") { showingClearConfirmation = true }
                        .disabled(entries.isEmpty)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            Divider()

            if rows.isEmpty {
                ContentUnavailableView(onlyBlocked ? "Rien de bloqué" : "Historique vide",
                                       systemImage: onlyBlocked ? "nosign" : "clock")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(rows) {
                    TableColumn("Date") { e in
                        Text(e.date.formatted(date: .abbreviated, time: .standard)).foregroundStyle(Theme.dim)
                    }
                    .width(min: 130, ideal: 150)
                    TableColumn("Application") { e in Text(e.appName).lineLimit(1) }
                    TableColumn("Destination") { e in
                        Text(e.destination).font(.vigieMono)
                            .foregroundStyle(e.verdict == .blocked ? Theme.block : Theme.mono)
                    }
                    TableColumn("Port") { e in
                        Text("\(e.remotePort ?? "–") \(e.transport)").font(.vigieMono).foregroundStyle(Theme.dim)
                    }
                    .width(80)
                    TableColumn("↑") { e in Text(Format.bytes(UInt64(max(0, e.bytesOut)))).font(.vigieMono) }
                        .width(70)
                    TableColumn("↓") { e in Text(Format.bytes(UInt64(max(0, e.bytesIn)))).font(.vigieMono) }
                        .width(70)
                    TableColumn("État") { e in VerdictPill(verdict: e.verdict) }
                        .width(90)
                }
            }
        }
        .confirmationDialog("Effacer tout l'historique ?", isPresented: $showingClearConfirmation) {
            Button("Effacer", role: .destructive) {
                try? model.context.delete(model: HistoryEntry.self)
                try? model.context.save()
            }
        }
    }
}
