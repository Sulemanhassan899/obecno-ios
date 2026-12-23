# Notifications & Reminders — test results (2026-12-15)

## Pass
- Unit: Reminder plan skips check-out until checked in
- Unit: Reminder plan schedules check-out + break after check-in
- Unit: Reminder titles / duration options
- Live: `-schedule_test_notification` fired banner **Obecno test reminder** / *Notifications and reminders are working.* (screenshot `01_after_test_fire.png`)
- Live: DeliveredNotifications contains `obecno_rem_test_*` for `com.obecno.employee`
- Live: Pending schedule contains 14-day lookahead `check_in` + `check_in_missed` only (expected while not checked in)
- Foreground presentation: AppDelegate `willPresent` → banner + sound (banner visible over login)

## Notes
- `simctl privacy grant notifications` fails on this runtime; permission already authorized from prior use (delivery succeeded).
- Check-out / break pending only after a check-in punch (Flutter parity).
- Reminder Settings: added back button, reschedule on open, and **Send test notification (5s)** control.
