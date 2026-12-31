import SwiftUI

/// Shared colors, gradients and card style for the dark look.
enum Theme {
    // Background: deep navy-black with a soft blue glow at the top.
    static let background = Color(red: 0.035, green: 0.043, blue: 0.070)
    static let backgroundGlow = Color(red: 0.11, green: 0.21, blue: 0.42)

    // Cards, fields and lines.
    static let surface = Color(red: 0.075, green: 0.092, blue: 0.135)
    static let surfaceRaised = Color(red: 0.105, green: 0.128, blue: 0.185)
    static let field = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.08)
    static let divider = Color.white.opacity(0.08)

    // Accent and status colors.
    static let accent = Color(red: 0.38, green: 0.63, blue: 1.00)
    static let accentDeep = Color(red: 0.23, green: 0.40, blue: 0.92)
    static let keep = Color(red: 0.30, green: 0.85, blue: 0.55)
    static let move = Color(red: 0.42, green: 0.68, blue: 1.00)
    static let delete = Color(red: 1.00, green: 0.42, blue: 0.40)
    static let warning = Color(red: 1.00, green: 0.72, blue: 0.30)

    // Text colors, strongest to faintest.
    static let text = Color.white
    static let textSecondary = Color.white.opacity(0.72)
    static let textTertiary = Color.white.opacity(0.48)
    static let textFaint = Color.white.opacity(0.28)

    static let cardCorner: CGFloat = 18
    static let pagePadding: CGFloat = 16

    /// Blue gradient for the main buttons.
    static let primaryGradient = LinearGradient(
        colors: [
            Color(red: 0.27, green: 0.49, blue: 0.98),
            Color(red: 0.16, green: 0.32, blue: 0.84)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Deep navy page background with a soft glow at the top.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            LinearGradient(
                colors: [Theme.backgroundGlow.opacity(0.55), Theme.background.opacity(0)],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }
}

private struct CardModifier: ViewModifier {
    var padding: CGFloat
    var raised: Bool

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(raised ? Theme.surfaceRaised : Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
    }
}

extension View {
    /// Rounded dark card with a thin edge. Used for most blocks.
    func card(padding: CGFloat = 16, raised: Bool = false) -> some View {
        modifier(CardModifier(padding: padding, raised: raised))
    }
}

/// Small label above a group of controls.
struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textTertiary)
    }
}
