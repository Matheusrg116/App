import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum AppColor {
    static let bg = Color(hex: 0x12111A)
    static let surface = Color(hex: 0x1B1A26)
    static let surfaceAlt = Color(hex: 0x262537)
    static let stroke = Color(hex: 0x2F2D44)
    static let text = Color(hex: 0xF2F1F8)
    static let textMuted = Color(hex: 0x8F8DA8)
    static let blue = Color(hex: 0x5AA9FF)
    static let red = Color(hex: 0xFF6B81)
    static let gold = Color(hex: 0xFFD02E)
    static let silver = Color(hex: 0xC0C4D6)
    static let bronze = Color(hex: 0xE0A06A)
    static let win = Color(hex: 0x3DDC97)
    static let hud = Color(hex: 0x12111A, alpha: 0.85)
}

/// As 3 cores do app (roxo, azul, verde).
enum AppTheme {
    static let names = ["Roxo", "Azul", "Verde"]
    static let accents: [UInt32] = [0x8B5CF6, 0x3B82F6, 0x22C55E]
    static let lights: [UInt32] = [0xB49BFF, 0x8CBBFF, 0x86EFAC]
    static let darks: [UInt32] = [0x6D3FD6, 0x2459B8, 0x15803D]

    static func accent(_ i: Int) -> Color { Color(hex: accents[clamp(i)]) }
    static func light(_ i: Int) -> Color { Color(hex: lights[clamp(i)]) }
    static func dark(_ i: Int) -> Color { Color(hex: darks[clamp(i)]) }
    private static func clamp(_ i: Int) -> Int { i < 0 || i >= accents.count ? 0 : i }
}

/// Estilos de botão do app.
struct PrimaryButtonStyle: ButtonStyle {
    private var profile = Profile.shared
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(enabled
                        ? LinearGradient(colors: [AppTheme.accent(profile.appColor), AppTheme.dark(profile.appColor)],
                                         startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [AppColor.surfaceAlt, AppColor.surfaceAlt],
                                         startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(AppColor.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(AppColor.surface)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppColor.stroke, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(AppColor.surface)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppColor.stroke, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }

    /// Fundo escuro padrão das telas.
    func screenBackground() -> some View {
        self.background(AppColor.bg.ignoresSafeArea())
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .bold))
            .tracking(1.2)
            .foregroundColor(AppColor.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}
