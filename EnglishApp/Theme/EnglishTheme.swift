import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum AppVersion {
    static let current = "1.5.0"
    static let build = "19"
    static let repoSlug = "Anymoice/English"
    static let releasesPageURL = URL(string: "https://github.com/Anymoice/English/releases")!
    static let latestDirectIPAURL = URL(string: "https://github.com/Anymoice/English/releases/latest/download/English.ipa")!
}

/// Unified 4-tier corner-radius & editorial layout tokens (v1.4.0 Design System)
enum EnglishRadius {
    /// 5pt — inline badges, speaker tags, micro grammatical markers
    static let xs: CGFloat = 5
    /// 8pt — text fields, option rows, inner surface blocks, compact pills
    static let sm: CGFloat = 8
    /// 12pt — passage paragraph cards, question docks, list row cards
    static let md: CGFloat = 12
    /// 16pt — top-level dashboard cards, sheets, hero containers
    static let lg: CGFloat = 16
}

enum EnglishMotion {
    static let snappy: Animation = .snappy(duration: 0.22, extraBounce: 0)
    static let micro: Animation = .easeOut(duration: 0.15)
}

enum EnglishFontStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case timesNewRoman = "times"
    case newYork = "serif"
    case georgia = "georgia"
    case palatino = "palatino"
    case baskerville = "baskerville"
    case sfPro = "sans"
    case sfRounded = "rounded"
    case menloMono = "mono"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .timesNewRoman: return "Times New Roman"
        case .newYork: return "New York"
        case .georgia: return "Georgia"
        case .palatino: return "Palatino"
        case .baskerville: return "Baskerville"
        case .sfPro: return "SF Pro"
        case .sfRounded: return "SF Rounded"
        case .menloMono: return "Menlo Mono"
        }
    }

    var shortTag: String {
        switch self {
        case .timesNewRoman: return "考卷原印"
        case .newYork: return "现代衬线"
        case .georgia: return "学术书刊"
        case .palatino: return "人文书体"
        case .baskerville: return "英式古典"
        case .sfPro: return "现代无衬"
        case .sfRounded: return "柔和圆体"
        case .menloMono: return "精准等宽"
        }
    }

    var subtitle: String {
        switch self {
        case .timesNewRoman: return "剑雅与考研真题标准印刷体，1:1 还原纸质考卷手感"
        case .newYork: return "Apple 原生屏显衬线体，高分屏边缘锐利清晰"
        case .georgia: return "经济学人与学术期刊常用，字怀饱满极易扫读"
        case .palatino: return "经典人文主义衬线，行气舒展适合长篇精读"
        case .baskerville: return "传统英式出版衬线，粗细对比优雅富有书卷气"
        case .sfPro: return "纯净现代无衬线体，紧凑利落无装饰干扰"
        case .sfRounded: return "温润圆角无衬线体，长时间背词与夜间刷题更柔和"
        case .menloMono: return "等宽字符对齐，适合拼写核对与长难句成分拆解"
        }
    }

    var isSerifFamily: Bool {
        switch self {
        case .timesNewRoman, .newYork, .georgia, .palatino, .baskerville:
            return true
        case .sfPro, .sfRounded, .menloMono:
            return false
        }
    }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let isBold = (weight == .bold || weight == .heavy || weight == .black || weight == .semibold)
        switch self {
        case .timesNewRoman:
            return .custom(isBold ? "TimesNewRomanPS-BoldMT" : "TimesNewRomanPSMT", size: size)
        case .newYork:
            return .system(size: size, weight: weight, design: .serif)
        case .georgia:
            return .custom(isBold ? "Georgia-Bold" : "Georgia", size: size)
        case .palatino:
            return .custom(isBold ? "Palatino-Bold" : "Palatino-Roman", size: size)
        case .baskerville:
            if weight == .semibold || weight == .medium {
                return .custom("Baskerville-SemiBold", size: size)
            }
            return .custom(isBold ? "Baskerville-Bold" : "Baskerville", size: size)
        case .sfPro:
            return .system(size: size, weight: weight, design: .default)
        case .sfRounded:
            return .system(size: size, weight: weight, design: .rounded)
        case .menloMono:
            return .system(size: size, weight: weight, design: .monospaced)
        }
    }

    #if os(iOS)
    func uiFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let isBold = (weight == .bold || weight == .heavy || weight == .black || weight == .semibold)
        switch self {
        case .timesNewRoman:
            return UIFont(name: isBold ? "TimesNewRomanPS-BoldMT" : "TimesNewRomanPSMT", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case .newYork:
            let base = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
            if let desc = base.withDesign(.serif) {
                return UIFont(descriptor: desc, size: size)
            }
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .georgia:
            return UIFont(name: isBold ? "Georgia-Bold" : "Georgia", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case .palatino:
            return UIFont(name: isBold ? "Palatino-Bold" : "Palatino-Roman", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case .baskerville:
            let name = (weight == .semibold || weight == .medium)
                ? "Baskerville-SemiBold"
                : (isBold ? "Baskerville-Bold" : "Baskerville")
            return UIFont(name: name, size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case .sfPro:
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .sfRounded:
            let base = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
            if let desc = base.withDesign(.rounded) {
                return UIFont(descriptor: desc, size: size)
            }
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .menloMono:
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        }
    }
    #endif
}

enum EnglishFontSizeScale: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact = "compact"
    case standard = "standard"
    case comfortable = "comfortable"
    case large = "large"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .compact: return "紧凑"
        case .standard: return "标准"
        case .comfortable: return "舒适"
        case .large: return "大字"
        }
    }

    var delta: CGFloat {
        switch self {
        case .compact: return -1.5
        case .standard: return 0.0
        case .comfortable: return 1.5
        case .large: return 3.0
        }
    }

    var pointPreview: String {
        switch self {
        case .compact: return "14.5pt"
        case .standard: return "16pt"
        case .comfortable: return "17.5pt"
        case .large: return "19pt"
        }
    }
}

enum EnglishPalette {
    /// Optimal academic English reading measure (65–75 chars per line on wide Mac/iPad panes)
    static let editorialMaxMeasure: CGFloat = 680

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

    /// Subtle nested block fill (#EFEFF2 Light / #1F1F23 Dark) — borderless inner hierarchy
    static func subtleFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.064)
            : Color.black.opacity(0.038)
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

    /// Hairline monochrome border (0.5pt) — reserved strictly for outermost cards
    static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.072)
    }

    /// Restrained Logo terracotta-cognac brown micro-accent (#A85D42 Light / #CC7D60 Dark)
    static func logoBrown(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.80, green: 0.49, blue: 0.38)
            : Color(red: 0.659, green: 0.365, blue: 0.259)
    }

    static func logoBrownSoft(for scheme: ColorScheme) -> Color {
        logoBrown(for: scheme).opacity(scheme == .dark ? 0.16 : 0.10)
    }
}

struct EnglishFlatCardModifier: ViewModifier {
    var cornerRadius: CGFloat = EnglishRadius.lg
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
                            ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.52)
                            : EnglishPalette.border(for: colorScheme),
                        lineWidth: highlightBorder ? 0.9 : 0.5
                    )
            )
    }
}

/// Borderless inner surface modifier — replaces nested box-in-box borders with clean tonal depth
struct EnglishInnerSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = EnglishRadius.sm
    var tintBrown: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tintBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            )
    }
}

/// Book-margin 2pt vertical rule for translations, model essay stages, and margin annotations (zero surrounding box border)
struct EnglishEditorialLeftRuleModifier: ViewModifier {
    var useAccent: Bool = true
    var fillBackground: Bool = true
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(.leading, 11)
            .padding(.trailing, fillBackground ? 10 : 2)
            .padding(.vertical, fillBackground ? 8.5 : 3)
            .background(
                RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous)
                    .fill(fillBackground ? EnglishPalette.subtleFill(for: colorScheme).opacity(0.72) : Color.clear)
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(useAccent ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.78) : EnglishPalette.border(for: colorScheme))
                    .frame(width: 2.2)
                    .padding(.vertical, fillBackground ? 6 : 2)
            }
    }
}

/// Plain unboxed monospaced metadata text so static stats never compete visually with clickable buttons
struct EnglishPlainMetaText: View {
    let text: String
    var highlight: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: highlight ? .bold : .medium, design: .monospaced))
            .foregroundStyle(highlight ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
    }
}

struct EnglishPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.986 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(EnglishMotion.micro, value: configuration.isPressed)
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
        RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous)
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
    func englishFlatCard(cornerRadius: CGFloat = EnglishRadius.lg, highlightBorder: Bool = false) -> some View {
        modifier(EnglishFlatCardModifier(cornerRadius: cornerRadius, highlightBorder: highlightBorder))
    }

    func englishInnerSurface(cornerRadius: CGFloat = EnglishRadius.sm, tintBrown: Bool = false) -> some View {
        modifier(EnglishInnerSurfaceModifier(cornerRadius: cornerRadius, tintBrown: tintBrown))
    }

    func englishEditorialLeftRule(useAccent: Bool = true, fillBackground: Bool = true) -> some View {
        modifier(EnglishEditorialLeftRuleModifier(useAccent: useAccent, fillBackground: fillBackground))
    }

    /// Displays native macOS resize cursor when hovering split-pane dividers (no-op on iOS/iPadOS).
    @ViewBuilder
    func englishResizeCursor(horizontal: Bool) -> some View {
        #if os(macOS)
        self.onHover { inside in
            if inside {
                (horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push()
            } else {
                NSCursor.pop()
            }
        }
        #else
        self
        #endif
    }
}
