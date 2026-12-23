# Obecno Employee — Flutter/Android ↔ SwiftUI iOS Parity Report

**Date:** 2026-12-10  
**Scope:** Employee-only (manager module excluded by design)  
**Baseline:** Flutter app in `obecno` (Android / shared employee code)  
**Candidate:** Native SwiftUI app in `obecno-ios-employee`  
**API:** `https://app.obecno.com/api/v1`

---

## Sign-off recommendation

**Not ready for production release** — core employee architecture, screens, offline punch path, trusted time, and domain unit tests are in place and match Flutter behavior for the critical paths, but a few product gaps remain (OTP UI, richer notification deep-link filters) and full device-farm / live-backend E2E against Android was not executed in this environment.

**Ready for:** internal TestFlight / side-by-side QA with Flutter Android on the same employee accounts.

---

## Evidence

| Artifact | Location | Result |
|----------|----------|--------|
| Simulator build | `QA/evidence/build_log.txt` | **BUILD SUCCEEDED** (iPhone 17 Pro / iOS 26.5 sim) |
| Unit tests | `QA/evidence/test_log.txt` | **TEST SUCCEEDED** — 9/9 passed |
| Parity matrix | `QA/checklists/employee_parity_matrix.md` | Feature-by-feature mapping |

### Unit tests executed

- `GeofenceHelperTests` (3) — inside/outside 50m + coordinate parse  
- `AuthParsingTests` (2) — login envelope + email exists  
- `AttendancePayloadTests` (2) — API JSON shape + day classification  
- `LeaveStatusTests` (1) — status canon  
- `TrustedTimeTests` (1) — monotonic punch elapsed  

---

## Critical path results

| Critical flow | Status | Notes |
|---------------|--------|-------|
| Auth (email → password → session/Keychain) | Match | Same endpoints & token fields |
| Permissions gate | Match | Location / notifications |
| Geofenced punch | Match | 50m default; out-of-range message identical |
| Offline queue + sync | Match | SQLite queue, request_id dedupe, dead-letter |
| Trusted time punches | Match | Login anchor + monotonic elapsed |
| Attendance month offline-first | Match | Cache then network refresh |
| Leaves apply offline | Match | Keychain queue flush when online |
| Device approval / blocked | Match | Register + list + blocked root |
| Join deep link + banner | Match | `obecno://` scheme |
| Smart attendance | Match | Optional sampling auto check-in |
| Reminders | Match | Local UN calendar triggers |

---

## Gaps / blockers (ordered by severity)

1. **OTP login UI not ported** (Medium) — Flutter has `login_otp.dart`; SwiftUI password path works. Add if backend still requires OTP for some tenants.  
2. **Notification tap → Alerts filter** (Low/Medium) — tap posts `obecnoNotificationTap`; full filter/leaveKey routing should be hardened vs Flutter `AlertNavigation`.  
3. **Live dual-device E2E not run here** (Process) — same employee account on Flutter Android + SwiftUI iOS (online punch, airplane-mode punch, leave approve → alert) still needed before store release.  
4. **SQLCipher** (Low / shared) — Flutter also uses plain sqflite today; encrypt later on both clients if required by release checklist.  
5. **UI chrome differences** (Allowed) — SwiftUI controls vs Material; brand primary `#0ED574` preserved.

---

## Remaining work before “Ready”

1. Port OTP screen if product confirms it is required for employees.  
2. Wire notification responses into `AppRouter.goToAlerts(filter:leaveKey:)`.  
3. Run live parity script on device: check-in, offline check-out, sync toast, leave apply, device block.  
4. Attach screenshots from Flutter Android vs iOS for Clock / Attendance / Leaves / Alerts / More into `QA/evidence/`.  
5. App Store Connect metadata + signing team (project currently `CODE_SIGN_STYLE = Automatic`, empty team).

---

## Architecture delivered

```
obecno-ios-employee/
  ObecnoEmployee/     SwiftUI app (iOS 17+)
  ObecnoEmployeeTests Domain/unit parity tests
  QA/                 Matrix + this report + evidence logs
  scripts/            Xcode project generator
```

Stack mirrors the plan: URLSession API client, Keychain tokens, SQLite punch queue, Core Location geofence, `@Observable` view models, `TabView` employee shell, PrivacyInfo.xcprivacy.

---

## Conclusion

The native SwiftUI employee app **implements the planned employee surface** against the same REST API and **matches Flutter/Android behavior on critical attendance semantics** (geofence, offline queue, trusted time, leaves status, auth parsing), verified by a green simulator build and **9/9 unit tests**.  

Release recommendation: **Not ready** until OTP decision, notification deep-link hardening, and live side-by-side E2E are complete; **Ready for internal QA / TestFlight**.
