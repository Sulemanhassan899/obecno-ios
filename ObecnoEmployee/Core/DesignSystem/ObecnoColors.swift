import SwiftUI

/// Mirrors `lib/core/constants/all_colors.dart` (Flutter Android).
enum ObecnoColors {
    static let transparent = Color.clear

    static let white = Color.white
    static let whiteF9 = Color(hex: 0xF9F9F9)
    static let whiteF8 = Color(hex: 0xF8F8F8)
    static let whiteF7 = Color(hex: 0xF7F7F7)
    static let whiteF5 = Color(hex: 0xF5F5F5)
    static let white3 = Color(hex: 0xF4F4F4)
    static let white1 = Color(hex: 0xEEEEEE)

    static let black = Color.black
    static let black10 = Color(hex: 0x111111)
    static let black20 = Color(hex: 0x222222)
    static let black150 = Color(hex: 0x666666)
    static let black200 = Color(hex: 0x333333)

    static let primary = Color(hex: 0x0ED574)
    static let primarySoft = Color(hex: 0xACF2D0)
    /// Aliases used by earlier SwiftUI screens
    static let danger = Color(hex: 0xCF1B2B)
    static let warning = Color(hex: 0xF3C900)
    static let text = Color.black

    /// Flutter `kBlue` — forgot-password link.
    static let blue = Color(hex: 0x2563EB)
    static let secondary = Color(hex: 0x56CCF2)
    static let secondaryYellow = Color(hex: 0xF3C900)
    /// Break badge (`kYellowColor`)
    static let yellow = Color(hex: 0xF9C433)
    static let yellowLight = Color(hex: 0xBA8F19)
    static let secondaryPink = Color(hex: 0xFF2D55)
    static let secondaryGreen = Color(hex: 0x34C759)

    static let grey = Color(hex: 0x767676)
    static let grey50 = Color(hex: 0xBFBFBF)
    static let grey100 = Color(hex: 0x9D9D9D)
    static let greyContainer = Color(hex: 0xF0F3F5)
    static let greyContainer2 = Color(hex: 0xE0E0E0)

    static let red = Color(hex: 0xFF0000)
    static let red500 = Color(hex: 0xF44336)
    static let redBrand = Color(hex: 0xCF1B2B)

    /// Flutter `kgreenColor` / `kOrangeColor` — permission toasts.
    static let toastGreen = Color(hex: 0x2CA02C)
    static let toastOrange = Color(hex: 0xFF7F0E)
    /// Flutter `SnackbarHelper` default toast background `0xFF2F3136`.
    static let toastDark = Color(hex: 0x2F3136)

    static let subText = Color(hex: 0x545861)
    static let subText2 = Color(hex: 0x757575)

    /// Dark filled CTA (onboarding “Already have an account”, login Continue).
    static let primaryButton = Color(hex: 0x2C2E33)
    /// Green filled CTA default for MyButton.
    static let secondaryButton = Color(hex: 0x0ED574)

    static let background = Color(hex: 0xF7F9FA) // kbackground1
    static let background2 = Color(hex: 0xF4F4F4)
    /// Flutter `kbackground` — Account Info banner.
    static let infoBanner = Color(hex: 0xE3EEFF)
    static let surface = Color.white

    static let divider = Color(hex: 0xE3E7EB)
    static let border = Color(hex: 0xE6E6E6)

    /// Flutter `kBlue2` — Current Device label.
    static let blue2 = Color(hex: 0x6F9FE8)
    /// Flutter `kContainerYellowColor2` — Pending chip fill.
    static let containerYellow2 = Color(hex: 0xFCF6D4)
    /// Flutter `kContainerRedColor2` — Blocked/Rejected chip fill.
    static let containerRed2 = Color(hex: 0xFEEEEE)

    static let switchInactive = Color(hex: 0xB8BEC6)

    /// Attendance summary “Absent / Leaves”
    static let purple = Color(hex: 0x748BFF)
    /// Weekend strip background (`kContainerYellowColor`)
    static let containerYellow = Color(hex: 0xF7F0E5)
    /// Public holiday card tint
    static let holidayBlue = Color(hex: 0xD1E5FF)
    /// “On Leave” chip
    static let leaveChipBg = Color(hex: 0xE8F1FF)
    static let leaveChipText = Color(hex: 0x6B9EFF)
}

extension Color {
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
