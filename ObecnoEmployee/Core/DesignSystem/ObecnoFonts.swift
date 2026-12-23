import SwiftUI

/// Mirrors `AppFonts` + `AppText` / `TextWidget` from Flutter.
enum ObecnoFont {
    static let poppins = "Poppins"
    static let arvo = "Arvo"

    static func poppins(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin: name = "Poppins-Thin"
        case .light: name = "Poppins-Light"
        case .regular: name = "Poppins-Regular"
        case .medium: name = "Poppins-Medium"
        case .semibold: name = "Poppins-SemiBold"
        case .bold: name = "Poppins-Bold"
        case .heavy: name = "Poppins-ExtraBold"
        case .black: name = "Poppins-Black"
        default: name = "Poppins-Regular"
        }
        return .custom(name, size: size)
    }

    static func arvo(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Arvo-Bold" : "Arvo-Regular", size: size)
    }
}

struct AppText: View {
    let text: String
    var size: CGFloat = 16
    var weight: Font.Weight = .regular
    var color: Color = ObecnoColors.black
    var align: TextAlignment = .center
    var family: String = ObecnoFont.poppins
    var lineSpacing: CGFloat = 0
    var maxLines: Int? = nil

    var body: some View {
        Text(text)
            .font(family == ObecnoFont.arvo
                ? ObecnoFont.arvo(size, bold: weight == .bold || weight == .semibold || weight == .heavy)
                : ObecnoFont.poppins(size, weight: weight))
            .foregroundStyle(color)
            .multilineTextAlignment(align)
            .lineSpacing(lineSpacing)
            .lineLimit(maxLines)
            .tracking(-0.56)
    }

    static func h1(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 32, weight: .bold, color: color, align: align)
    }

    static func h2(_ text: String, color: Color = ObecnoColors.black, family: String = ObecnoFont.poppins, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 28, weight: .bold, color: color, align: align, family: family)
    }

    static func h3(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 24, weight: .semibold, color: color, align: align)
    }

    static func h4(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 22, weight: .semibold, color: color, align: align)
    }

    static func h5(_ text: String, color: Color = ObecnoColors.black, weight: Font.Weight = .medium, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 18, weight: weight, color: color, align: align)
    }

    static func h6(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 16, weight: .medium, color: color, align: align)
    }

    static func p1(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 16, weight: .regular, color: color, align: align)
    }

    static func p2(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 14, weight: .regular, color: color, align: align)
    }

    static func p3(_ text: String, color: Color = ObecnoColors.black, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 18, weight: .regular, color: color, align: align)
    }

    static func caption(_ text: String, color: Color = ObecnoColors.grey, align: TextAlignment = .center) -> AppText {
        AppText(text: text, size: 12, weight: .regular, color: color, align: align)
    }

    static func button(_ text: String, color: Color = ObecnoColors.white, small: Bool = false) -> AppText {
        AppText(text: text, size: small ? 14 : 16, weight: .regular, color: color, align: .center, maxLines: 1)
    }

    static func bigNumber(_ text: String, size: CGFloat = 62, color: Color = ObecnoColors.black) -> AppText {
        AppText(text: text, size: size, weight: .bold, color: color, align: .center)
    }

    /// Flutter `AppText.bigNumber3` — clock face.
    static func bigNumber3(_ text: String, color: Color = ObecnoColors.black) -> AppText {
        AppText(text: text, size: 80, weight: .regular, color: color, align: .center)
    }
}
