# Employee parity matrix (Flutter/Android → SwiftUI iOS)

Baseline: Flutter employee side in `/Users/hassan/Downloads/obecno`  
Target: `obecno-ios-employee` SwiftUI app  
Date: 2026-12-10

| Area | Flow / capability | Flutter | iOS SwiftUI | Result | Notes |
|------|-------------------|---------|-------------|--------|-------|
| Launch | Splash session restore | Yes | Yes | Match | Routes via prefs + auth bootstrap |
| Launch | Onboarding slides | Yes | Yes | Match | 5 slides + demo/login/legal |
| Launch | Book a demo ticket | Yes | Yes | Match | `POST /employee/tickets` |
| Auth | Email check | Yes | Yes | Match | `POST /auth/login` email-only |
| Auth | Password login | Yes | Yes | Match | remember_me + token cache |
| Auth | Forgot password | Yes | Yes | Match | |
| Auth | Employee-only gate | Shared app | Hard gate | Match* | Managers see unsupported screen |
| Auth | Permissions screen | Yes | Yes | Match | Location + notifications + motion copy |
| Clock | Live clock UI | Yes | Yes | Match | |
| Clock | Check-in/out/break | Yes | Yes | Match | Actions `checkin/checkout/breakout/breakin` |
| Clock | Geofence 50m | Yes | Yes | Match | Unit tested |
| Clock | Offline punch queue | sqflite | SQLite | Match | Same DB name conceptually + request_id |
| Clock | Sync on reconnect | Yes | Yes | Match | SyncService |
| Clock | Trusted monotonic time | Yes | Yes | Match | Unit tested |
| Clock | Open-day session restore | Yes | Yes | Match | UserDefaults session |
| Clock | Leaves card → Leaves | Yes | Yes | Match | NavigationLink |
| Attendance | Month calendar | Yes | Yes | Match | Offline-first cache |
| Attendance | Day details | Yes | Yes | Match | Sheet |
| Attendance | Edit request | Yes | Yes | Match | Local + API post |
| Attendance | Merge today's punches | Yes | Yes | Match | |
| Leaves | Apply / types / history / holidays | Yes | Yes | Match | Offline apply queue |
| Leaves | Status canon | Yes | Yes | Match | Unit tested |
| Alerts | Filters + badge | Yes | Yes | Match | |
| Alerts | Leave decision sync | Yes | Yes | Match | |
| Alerts | Notification tap → Alerts | Yes | Partial | Gap | NotificationCenter hook present; full deep-filter wiring light |
| More | Profile / password / office / devices | Yes | Yes | Match | |
| More | Reminders | Yes | Yes | Match | UserNotifications |
| More | Help/feedback + legal CMS | Yes | Yes | Match | |
| More | Device blocked screen | Yes | Yes | Match | |
| Join | Deep link `obecno://` | Yes | Yes | Match | URL scheme in Info.plist |
| Join | Unverified banner | Yes | Yes | Match | |
| Join | You've joined screen | Yes | Yes | Match | |
| Smart attendance | Auto check-in sampling | Yes | Yes | Match | 60s poll when enabled |
| Platform | Privacy nutrition / Info.plist | Yes | Yes | Match | PrivacyInfo.xcprivacy |
| UI | Pixel-identical Material look | Flutter | SwiftUI | Allowed diff | Brand colors preserved (`#0ED574`) |
| Maps | Office map picker | Flutter maps | MapKit not required for employee punch | Match* | Coordinates + geofence sufficient for employee |
| Auth | OTP screen | Present in Flutter | Not ported | Gap | Password path is primary; OTP UI missing |
| Offline | Encrypted SQLCipher | Checklist future | Plain SQLite | Gap | Same as current Flutter (sqflite, not SQLCipher yet) |

\* Intentional product choice for employee-only iOS binary.
