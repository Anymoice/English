import SwiftUI

enum AppVersion {
    static let current = "1.0.0"
    static let build = "10"
    static let repoSlug = "Anymoice/English"
    static let releasesPageURL = URL(string: "https://github.com/Anymoice/English/releases")!
    static let latestDirectIPAURL = URL(string: "https://github.com/Anymoice/English/releases/latest/download/English.ipa")!
}

enum EnglishPalette {
    /// Monochrome page canvas (#F5F5F7 Light / #000000 Dark)
    static var canvas: Color {
        #if os(iOS)
        return Color(uiColor: .systemGroupedBackground)
        #else
        return Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// Flat monochrome card surface (#FFFFFF Light / #141416 Dark)
    static var surface: Color {
        #if os(iOS)
        return Color(uiColor: .secondarySystemGroupedBackground)
        #else
        return Color(nsColor: .controlBackgroundColor)
        #endif
    }

    /// Subtle nested block fill (#EFEFF2 Light / #1F1F23 Dark)
    static func subtleFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.068)
            : Color.black.opacity(0.044)
    }

    /// Primary monochrome ink (Black in Light / White in Dark)
    static var ink: Color {
        Color.primary
    }

    /// Inverted foreground on primary black/white fills
    static func invertedInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.07, green: 0.07, blue: 0.08)
            : Color.white
    }

    /// Secondary neutral gray ink
    static func mutedInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(white: 0.62)
            : Color(white: 0.44)
    }

    /// Hairline monochrome border (0.5pt)
    static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.075)
    }

    /// Restrained Logo terracotta-cognac brown micro-accent (#A85D42 Light / #CC7D60 Dark)
    static func logoBrown(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.80, green: 0.49, blue: 0.38)
            : Color(red: 0.659, green: 0.365, blue: 0.259)
    }

    static func logoBrownSoft(for scheme: ColorScheme) -> Color {
        logoBrown(for: scheme).opacity(scheme == .dark ? 0.17 : 0.105)
    }
}

struct EnglishFlatCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var highlightBorder: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(EnglishPalette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlightBorder
                            ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.55)
                            : EnglishPalette.border(for: colorScheme),
                        lineWidth: highlightBorder ? 1.0 : 0.5
                    )
            )
    }
}

struct EnglishPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.986 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct EnglishBrownBookmarkRibbon: View {
    @Environment(\.colorScheme) private var colorScheme
    var width: CGFloat = 12
    var height: CGFloat = 18

    var body: some View {
        Image(systemName: "bookmark.fill")
            .font(.system(size: width, weight: .bold))
            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            .frame(width: width + 4, height: height)
    }
}

struct EnglishSettingIconBadge: View {
    let symbol: String
    var useLogoBrown: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fg = useLogoBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink
        let bg = useLogoBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme)
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(bg)
            .frame(width: 28, height: 28)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(fg)
            }
    }
}

extension View {
    func englishFlatCard(cornerRadius: CGFloat = 16, highlightBorder: Bool = false) -> some View {
        modifier(EnglishFlatCardModifier(cornerRadius: cornerRadius, highlightBorder: highlightBorder))
    }
}
