import SwiftUI
import UIKit

/// Loads PNGs from Flutter `assets/images` and `assets/navigation` copied into the app bundle.
enum ObecnoAsset {
    // Brand / splash
    static let logoMainName = "obecno_mainlogo_name"
    static let logoMain = "obecno_logo_main"
    static let rightArrow = "right_arrow"
    static let demoReq = "demo_req"
    static let emailIcon = "email"
    static let downBlack = "down_black"

    // Onboarding
    static let onboarding1 = "onboarding_1"
    static let onboarding2 = "onboarding_2"
    static let onboarding3 = "onboarding_3"
    static let onboarding4 = "onboarding_4"
    static let onboarding5 = "onboarding_5"

    // Clock
    static let checkInHand = "check_in_hand"
    static let mugHotWhite = "mug_hot_white"
    static let mugHot = "mug_hot"
    static let mugHotYellow = "mug_hot_yellow"
    static let locationDot = "location-dot"
    static let locationDot2 = "location_dot_2"
    static let apple = "apple"
    static let android = "android"
    static let desktop = "desktop"
    static let leavesBg = "leaves_bg_icon"
    static let enablePermission = "enable_permission"
    static let locationPin = "location_pin"
    static let bell = "bell"
    static let location = "location"
    static let pen = "pen"
    static let arrowNextBlack = "arrow_next_black"
    static let clipboardClock = "clipboard_clock"
    static let calendarDay = "calendar_day"
    static let trashBin = "trash_bin"
    static let dummyMaps = "dummy_maps"
    static let gpsPin = "gps_pin"
    static let activeClockIcon = "active_clock_icon"
    static let clockGrey = "Clock_grey"
    /// Flutter `Assets.imagesCircleCheckTick` — success toast leading icon.
    static let circleCheckTick = "circle_check_tick"
    static let circleCheckDown = "circle_check_down"
    static let circleCheckUp = "circle_check_up"

    // Attendance
    static let calendar = "calender"
    static let triangleExclamation = "triangle_exclamation"
    static let userPen = "user_pen"

    // Leaves
    static let leavesFilledIcon = "leaves_filled_icon"
    static let leaveIcon = "leave_icon"
    static let infoCircle = "info_circle"
    static let yellowTriangle = "yellow_triangle"
    static let check = "check"
    static let xmark = "xmark"
    static let clockBlack = "clock_black"
    static let folderOpen = "folder_open"
    static let calendarStar = "calendar_star"

    // Alerts
    static let reminderClock = "reminder_clock"
    static let userImage = "userimage"
    static let linkDevices = "link_devices"

    // More / profile
    static let setting = "setting"
    static let officeLocation = "office_location_icon"
    static let sparkle = "sparkle"
    static let key = "key"
    static let terms = "terms"
    static let privacy = "privacy"
    static let info = "info"
    static let logout = "logout"
    static let profileEditPen = "profile_edit_pen"

    // Nav
    static let navClockActive = "active_clock_icon"
    static let navClockInactive = "unactive_clock_icon"
    static let navAttendanceActive = "active_attendence_icon"
    static let navAttendanceInactive = "unactive_attendence_icon"
    static let navAlertsActive = "active_alerts_icon"
    static let navAlertsInactive = "unactive_alerts_icon"
    static let navAlertsBadge = "active_alerts_badge_icon"
    static let navMoreActive = "active_more_icon"
    static let navMoreInactive = "unactive_more_icon"

    static func image(_ name: String, folder: String = "Images") -> Image {
        if let ui = uiImage(name, folder: folder) {
            return Image(uiImage: ui)
        }
        return Image(systemName: "photo")
    }

    static func uiImage(_ name: String, folder: String = "Images") -> UIImage? {
        let candidates = [
            Bundle.main.path(forResource: name, ofType: "png", inDirectory: folder),
            Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Resources/\(folder)"),
            Bundle.main.path(forResource: name, ofType: "png"),
        ]
        for path in candidates.compactMap({ $0 }) {
            if let img = UIImage(contentsOfFile: path) { return img }
        }
        return UIImage(named: name)
    }
}

struct ObecnoImage: View {
    let name: String
    var folder: String = "Images"
    var height: CGFloat? = nil
    var width: CGFloat? = nil
    var fit: ContentMode = .fit

    var body: some View {
        ObecnoAsset.image(name, folder: folder)
            .resizable()
            .aspectRatio(contentMode: fit)
            .frame(width: width, height: height)
    }
}
