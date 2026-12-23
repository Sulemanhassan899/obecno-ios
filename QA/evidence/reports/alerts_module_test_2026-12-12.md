# Alerts module live QA — 2026-12-12

Device: iPhone 17 Pro (8503BD19…) iOS 26.5 · Build: Debug-iphonesimulator ObecnoEmployee

## Steps
1. Rebuild + install + launch
2. Open Alerts tab
3. Exercise filters (All / Reminder / Leaves / Device / Check-In)
4. `simctl push` check-in notification while on Alerts
5. Open month/year picker from Alerts header

## Results
| Check | Result |
|-------|--------|
| Alerts tab opens | PASS — month header, filter chips, empty state |
| Filter chips | PASS — All/Reminder/Leaves/Device/Check-In visible; Check-Out via scroll |
| Reminder filter empty before item | PASS |
| Notification banner (sound/alert) | PASS — "Time to check in" banner shown |
| Notification → AlertItem in list | PASS — "12 Dec - Today" + title/body/time |
| Check-In filter shows check-in item | PASS |
| Leaves filter excludes reminder | PASS — "No alerts" |
| Month picker sheet (solid white) | See screenshot `alerts_test_month_picker.png` |
| Nav Alerts selected (green) | PASS |

## Evidence
- `QA/evidence/screens/alerts_test_boot.png`
- `QA/evidence/screens/alerts_test_filters.png`
- `QA/evidence/screens/alerts_test_with_item.png`
- `QA/evidence/screens/alerts_test_month_picker.png`

## Not fully exercised live
- Cold-start notification → Alerts deep link (needs kill + tap banner)
- Leave approve/reject decision card (needs manager action on backend)
- Device pending→approved transition
