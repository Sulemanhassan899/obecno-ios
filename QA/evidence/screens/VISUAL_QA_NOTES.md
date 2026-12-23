# Visual QA — clock + icon + demo removal (2026-12-12)

## Changes
1. **App icon** — opaque white-pack icon from `obecno_white_appicon` (green mark on white). Reinstalled so SpringBoard shows the new asset.
2. **demo_clock removed** — no `-visual_qa_root` / `demo_clock` / `seedVisualQA*` shortcuts in Swift sources. Splash → onboarding/auth/session only. Product **Book a demo** onboarding CTA remains.
3. **Login for E2E** — real auth (`Employee1@thedemo.com`), not a demo launcher.

## Live clock scenarios exercised (iOS sim)
| Scenario | Result | Evidence |
|---|---|---|
| Cold launch (no demo route) | Onboarding → login | `launched_no_demo.png` |
| Clock home + geofence label | TheDemo, `Not in [Office 5] range` | `clock_out_of_range.webp` |
| Check In | Toast `Checked In Successfully`; red Check Out; attendance card | `toast_checked_in_successfully.webp` |
| Break start | Yellow End Break + duration/end time | `clock_break_active.webp` |
| Break end | Back to Check Out | `clock_after_end_break.webp` |
| Attendance details sheet | Timeline Check-In / Break Start / Break End + Edit | `clock_attendance_details_sheet.webp` |
| Check Out | Card shows checkout time; Check In available again | `clock_checked_out_complete.webp` |

## Unit tests (Flutter `test/clock/*` → iOS)
`ObecnoEmployeeTests`: **20 tests, 0 failures** (`TEST SUCCEEDED`). Covers geofence, trusted time, overnight/session restore, toast copy/icons, auth/attendance/leave parsing. Log: `unit_test_rerun.log`.

## Notes
- Tenant title **TheDemo** is API company name, not the removed `demo_clock` QA path.
- Geofence UI correctly showed out-of-range while punches still succeeded for this tenant policy (same as prior live API behavior).
