import SwiftUI

/// Pastille d'état : Autorisé / Bloqué / Nouveau ?
struct VerdictPill: View {
    let verdict: Verdict
    var isNew: Bool = false

    private var style: (label: String, color: Color) {
        switch verdict {
        case .allowed: return (isNew ? "Nouveau" : "Autorisé", isNew ? Theme.accent : Theme.allow)
        case .blocked: return ("Bloqué", Theme.block)
        case .pending: return ("Nouveau ?", Theme.pending)
        }
    }

    var body: some View {
        Text(style.label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(style.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(style.color.opacity(0.15), in: Capsule())
    }
}

/// Mini-courbe d'activité.
struct Sparkline: View {
    let values: [Double]
    var color: Color = Theme.accent

    var body: some View {
        GeometryReader { geo in
            let maxValue = max(values.max() ?? 0, 1)
            let isFlat = (values.max() ?? 0) <= 0
            Path { path in
                guard values.count > 1 else {
                    path.move(to: CGPoint(x: 0, y: geo.size.height - 1))
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height - 1))
                    return
                }
                let step = geo.size.width / CGFloat(values.count - 1)
                for (i, v) in values.enumerated() {
                    let y = isFlat ? geo.size.height - 1
                        : geo.size.height - 1 - CGFloat(v / maxValue) * (geo.size.height - 2)
                    let point = CGPoint(x: CGFloat(i) * step, y: y)
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(isFlat ? Theme.dim.opacity(0.6) : color,
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Icône de l'application (celle du Finder).
struct AppIconView: View {
    let app: AppInfo
    var size: CGFloat = 22

    var body: some View {
        Image(nsImage: app.icon)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Carte grise des maquettes, avec un titre en petites capitales.
struct Card<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .kerning(0.6)
                    .foregroundStyle(Theme.dim)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Indicateur « En direct ».
struct LiveBadge: View {
    let isLive: Bool
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isLive ? Theme.accent : Theme.dim)
                .frame(width: 8, height: 8)
                .background(
                    Circle()
                        .fill((isLive ? Theme.accent : Theme.dim).opacity(0.25))
                        .frame(width: 16, height: 16)
                        .scaleEffect(pulse ? 1.15 : 0.85)
                )
            Text(isLive ? "En direct" : "Hors ligne")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isLive ? Theme.accent : Theme.dim)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Écran provisoire pour les vues des phases suivantes.
struct ComingSoonView: View {
    let title: String
    let systemImage: String
    let detail: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(detail)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.window)
    }
}
