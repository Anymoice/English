import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

enum EnglishPalette {
    static let canvas = dynamicColor(light: 0xFAF7F2, dark: 0x141518)
    static let surface = dynamicColor(light: 0xFFFFFF, dark: 0x23262B)
    static let ink = dynamicColor(light: 0x1E2024, dark: 0xF2EFE9)
    static let accent = dynamicColor(light: 0xD97757, dark: 0xEB8263)

    static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
    }

    static func mutedInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.56, green: 0.59, blue: 0.64)
            : Color(red: 0.42, green: 0.40, blue: 0.37)
    }

    private static func dynamicColor(light: UInt32, dark: UInt32) -> Color {
        let lr = CGFloat((light >> 16) & 0xFF) / 255.0
        let lg = CGFloat((light >> 8) & 0xFF) / 255.0
        let lb = CGFloat(light & 0xFF) / 255.0

        let dr = CGFloat((dark >> 16) & 0xFF) / 255.0
        let dg = CGFloat((dark >> 8) & 0xFF) / 255.0
        let db = CGFloat(dark & 0xFF) / 255.0

        #if canImport(AppKit)
        let nsColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: dr, green: dg, blue: db, alpha: 1.0)
                : NSColor(srgbRed: lr, green: lg, blue: lb, alpha: 1.0)
        }
        return Color(nsColor: nsColor)
        #elseif canImport(UIKit)
        let uiColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: dr, green: dg, blue: db, alpha: 1.0)
                : UIColor(red: lr, green: lg, blue: lb, alpha: 1.0)
        }
        return Color(uiColor: uiColor)
        #else
        return Color(red: lr, green: lg, blue: lb)
        #endif
    }
}

struct EnglishFlatCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 12
    var isHighlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .background(EnglishPalette.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isHighlighted ? EnglishPalette.accent : EnglishPalette.border(for: colorScheme),
                        lineWidth: isHighlighted ? 1.5 : 1
                    )
            )
    }
}

extension View {
    func englishFlatCard(cornerRadius: CGFloat = 12, isHighlighted: Bool = false) -> some View {
        modifier(EnglishFlatCardModifier(cornerRadius: cornerRadius, isHighlighted: isHighlighted))
    }
}

struct EnglishRowIconBadge: View {
    let systemName: String
    var tint: Color = EnglishPalette.accent

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
