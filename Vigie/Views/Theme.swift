import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Palette des maquettes (thème sombre, accent turquoise).
enum Theme {
    static let accent = Color(hex: 0x2DD4BF)
    static let allow = Color(hex: 0x34D399)
    static let block = Color(hex: 0xF87171)
    static let pending = Color(hex: 0xFBBF24)
    static let violet = Color(hex: 0xA78BFA)

    static let window = Color(hex: 0x1B1C20)
    static let sidebar = Color(hex: 0x232429)
    static let inspector = Color(hex: 0x1F2025)
    static let card = Color(hex: 0x26272D)
    static let field = Color(hex: 0x2A2B31)
    static let alertBackground = Color(hex: 0x24252B)

    static let text = Color(hex: 0xE8E9EC)
    static let dim = Color(hex: 0x8B8D96)
    static let mono = Color(hex: 0xB9BBC3)
    static let separator = Color.white.opacity(0.06)

    static func profileColor(_ name: String) -> Color {
        switch name {
        case "Maison": return accent
        case "Travail": return violet
        case "Wi-Fi public": return pending
        default: return dim
        }
    }

    static func color(for verdict: Verdict) -> Color {
        switch verdict {
        case .allowed: return allow
        case .blocked: return block
        case .pending: return pending
        }
    }
}

extension Font {
    static let vigieMono = Font.system(size: 11.5, design: .monospaced)
}

// MARK: - Formats

enum Format {
    private static let number: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.maximumFractionDigits = 1
        f.minimumFractionDigits = 0
        return f
    }()

    /// 12 Ko, 184 Mo, 1,2 Go…
    static func bytes(_ value: UInt64) -> String {
        if value == 0 { return "–" }
        let units = ["o", "Ko", "Mo", "Go", "To"]
        var v = Double(value)
        var i = 0
        while v >= 1000 && i < units.count - 1 {
            v /= 1000
            i += 1
        }
        if v >= 100 { v = v.rounded() }
        return (number.string(from: NSNumber(value: v)) ?? "\(v)") + " " + units[i]
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        bytesPerSecond < 1 ? "0 Ko/s" : bytes(UInt64(bytesPerSecond)) + "/s"
    }
}
