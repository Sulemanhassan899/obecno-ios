# Alerts module — full live QA (2026-12-12)

Device: iPhone 17 Pro `8503BD19…` · iOS 26.5 · Debug ObecnoEmployee

## Summary

| Area | Result |
|------|--------|
| Rebuild / install / launch | PASS |
| Alerts tab chrome (month + filters) | PASS |
| All / Reminder / Leaves / Device / Check-In / Check-Out filters | PASS |
| Leave Approved + Rejected cards | PASS |
| Device approved card | PASS |
| Reminder / check-in / check-out cards | PASS |
| Live `simctl push` → banner + AlertItem insert | PASS |
| Month/year sheet solid white Flutter match | PASS |
| Leave card tap → detail (seeded fake leave id) | N/A — no matching `LeaveRequest` in store |
| Warm notification **tap** → Alerts deep link | BLOCKED — banner tap via Device Hub did not fire `didReceive` |
| Cold start via notification tap | BLOCKED — requires NC tap; icon launch correctly stays on Clock |
| Manager leave approve/reject API | N/A — employee app |

## Evidence

- `alerts_full_02_all_cards.png` — all card types
- `alerts_full_03_leaves_filter.png` — Leaves only
- `alerts_full_04_device_filter.png` — Device only
- `alerts_full_05_checkout_filter.png` — Check-Out only
- `alerts_full_06_leave_banner.png` — Leave approved banner on Clock
- `alerts_full_10_badge_on_clock.png` / list — “Break ending soon” live insert
- `alerts_full_11_month_picker.png` — white month sheet

## Notes

- Live reminder/leave **banners** and list insertion verified with `simctl push`.
- Deep-link routing code is wired (`AlertNavigation` + Splash/RootView); Simulator automation could not reliably deliver `UNUserNotificationCenter` **tap** responses from remote-style pushes.
