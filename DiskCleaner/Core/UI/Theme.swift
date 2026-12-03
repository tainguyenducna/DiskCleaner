import AppKit
import SwiftUI

/// The app's look, chosen in the sidebar or the View menu. Light is the default.
enum ThemeMode: String, CaseIterable, Identifiable {
    case light, dark, system

    static let storageKey = "app.theme"
    static let defaultMode = ThemeMode.light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: L("Sáng", "Light")
        case .dark: L("Tối", "Dark")
        case .system: L("Theo hệ thống", "System")
        }
    }

    var systemImage: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        case .system: "circle.lefthalf.filled"
        }
    }

    /// Set on `NSApp.appearance`; `nil` follows macOS. Setting the app's appearance (rather than
    /// `preferredColorScheme`) also restyles dialogs, menus and system controls.
    var appearance: NSAppearance? {
        switch self {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        case .system: nil
        }
    }

    /// The stored value, or the default when missing or unknown.
    static func stored(_ raw: String?) -> ThemeMode {
        raw.flatMap(ThemeMode.init(rawValue:)) ?? defaultMode
    }
}

extension Color {
    /// `Color(hex: 0x22D3EE)`
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Two colours of a gradient: a feature's icon, a simulator's badge.
struct GradientPair: Hashable {
    let start: Color
    let end: Color

    var linear: LinearGradient {
        LinearGradient(colors: [start, end], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let green = GradientPair(start: Color(hex: 0x34D399), end: Color(hex: 0x059669))
    static let blue = GradientPair(start: Color(hex: 0x60A5FA), end: Color(hex: 0x2563EB))
    static let orange = GradientPair(start: Color(hex: 0xFDBA74), end: Color(hex: 0xEA580C))
    static let purple = GradientPair(start: Color(hex: 0xC4B5FD), end: Color(hex: 0x7C3AED))
    static let cyan = GradientPair(start: Color(hex: 0x22D3EE), end: Color(hex: 0x6366F1))
    static let pink = GradientPair(start: Color(hex: 0xF9A8D4), end: Color(hex: 0xDB2777))
    static let amber = GradientPair(start: Color(hex: 0xFCD34D), end: Color(hex: 0xD97706))
    static let teal = GradientPair(start: Color(hex: 0x5EEAD4), end: Color(hex: 0x0D9488))
    static let danger = GradientPair(start: Color(hex: 0xF87171), end: Color(hex: 0xDC2626))
    static let running = GradientPair(start: Color(hex: 0x34D399), end: Color(hex: 0x0EA5E9))

    /// Colours handed out to items such as simulators, one each.
    static let itemPalette: [GradientPair] = [.cyan, .purple, .orange, .pink, .green, .blue, .amber, .teal]

    /// The same colour for the same key on every launch (`hashValue` changes between launches).
    static func stable(for key: String, in palette: [GradientPair] = itemPalette) -> GradientPair {
        let sum = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        return palette[sum % palette.count]
    }
}

/// Colours of the current theme. Only flat colours and two background gradients: nothing
/// animates, so theming costs nothing at rest.
struct Palette {
    let isDark: Bool
    let text: Color
    let text2: Color
    let text3: Color
    let card: Color
    let cardRing: Color
    let cardShadow: Color
    /// Small pills and secondary buttons.
    let chip: Color
    /// Rows inside a card.
    let tile: Color
    let field: Color
    /// Drop target and focus colour.
    let drop: Color
    let dropText: Color
    let running: Color
    let pendingBorder: Color
    /// Button that must stand out from cards: white on dark, navy on light.
    let solid: Color
    let solidText: Color
    let toast: Color
    let toastText: Color
    let toastLink: Color
    /// Main action buttons.
    let accent: GradientPair

    /// Light rows tinted with the item's own colour (phương án C); dark rows stay glassy.
    func tileTint(_ pair: GradientPair) -> Color {
        isDark ? tile : pair.end.opacity(0.10)
    }

    /// Readable text in the item's colour on `tileTint`.
    func ink(_ pair: GradientPair) -> Color {
        isDark ? text2 : pair.end
    }

    static let light = Palette(
        isDark: false,
        text: Color(hex: 0x0F1B3D),
        text2: Color(hex: 0x3B4766),
        text3: Color(hex: 0x4A5676),
        card: .white,
        cardRing: Color(hex: 0x0F1B3D, opacity: 0.06),
        cardShadow: Color(hex: 0x0F1B3D, opacity: 0.07),
        chip: Color(hex: 0xEEF2FA),
        tile: Color(hex: 0xF3F5FA),
        field: .white,
        drop: Color(hex: 0x1D4ED8),
        dropText: Color(hex: 0x1D4ED8),
        running: Color(hex: 0x047857),
        pendingBorder: Color(hex: 0xA9B6D6),
        solid: Color(hex: 0x1D4ED8),
        solidText: .white,
        toast: .white,
        toastText: Color(hex: 0x0F1B3D),
        toastLink: Color(hex: 0x1D4ED8),
        accent: GradientPair(start: Color(hex: 0x2563EB), end: Color(hex: 0x1D4ED8))
    )

    static let dark = Palette(
        isDark: true,
        text: .white,
        text2: .white.opacity(0.8),
        text3: .white.opacity(0.7),
        card: .white.opacity(0.07),
        cardRing: .white.opacity(0.13),
        cardShadow: .black.opacity(0.25),
        chip: .white.opacity(0.1),
        tile: .white.opacity(0.06),
        field: .white.opacity(0.08),
        drop: Color(hex: 0x22D3EE),
        dropText: Color(hex: 0xA5F3FC),
        running: Color(hex: 0x6EE7B7),
        pendingBorder: .white.opacity(0.28),
        solid: .white,
        solidText: Color(hex: 0x1A1442),
        toast: .white.opacity(0.95),
        toastText: Color(hex: 0x1A1442),
        toastLink: Color(hex: 0x4338CA),
        accent: GradientPair(start: Color(hex: 0x0EA5C6), end: Color(hex: 0x6366F1))
    )
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.light
}

private struct FeatureColorsKey: EnvironmentKey {
    static let defaultValue = GradientPair.blue
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }

    /// Colours of the feature on screen, for its header icon and scan button.
    var featureColors: GradientPair {
        get { self[FeatureColorsKey.self] }
        set { self[FeatureColorsKey.self] = newValue }
    }
}

/// Full-window background of the theme: one static gradient (light) or a gradient with two
/// soft glows (dark).
struct ThemedBackground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Group {
            if palette.isDark {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x1A1442), Color(hex: 0x140F33), Color(hex: 0x0B1E33)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [Color(hex: 0x22D3EE, opacity: 0.26), .clear],
                                   center: UnitPoint(x: 0.85, y: -0.1), startRadius: 0, endRadius: 700)
                    RadialGradient(colors: [Color(hex: 0xA855F7, opacity: 0.28), .clear],
                                   center: UnitPoint(x: 0.1, y: 1.1), startRadius: 0, endRadius: 650)
                }
            } else {
                LinearGradient(colors: [Color(hex: 0xDDF6FF), Color(hex: 0xECF0FF), Color(hex: 0xFDEAF4)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .ignoresSafeArea()
    }
}
