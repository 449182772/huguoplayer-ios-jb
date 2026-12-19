import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255.0,
                  green: Double((hex >> 8) & 0xff) / 255.0,
                  blue: Double(hex & 0xff) / 255.0,
                  opacity: opacity)
    }
}

enum HugoTheme {
    static let bg = Color(hex: 0x0B0E17)
    static let panel = Color(hex: 0x151A27)
    static let panel2 = Color(hex: 0x1D2434)
    static let gold = Color(hex: 0xFFC857)
    static let text = Color(hex: 0xF6F7FB)
    static let sub = Color(hex: 0x9AA6BC)
    static let red = Color(hex: 0xFF3B55)
}

struct GoldButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(Color(hex: 0x1B1300))
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(LinearGradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xFFB347)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .cornerRadius(14)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct DarkCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(HugoTheme.panel)
            .cornerRadius(18)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }
}
extension View { func darkCard() -> some View { modifier(DarkCard()) } }
