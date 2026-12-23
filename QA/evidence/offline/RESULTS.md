# Offline / validation parity — Flutter → iOS (2026-12-15)

## Flutter reference (what we matched)

| Module | Offline | Validation |
|--------|---------|------------|
| **App shell** | Yellow banner `No internet connection` + toast `Internet not available` (authenticated) | — |
| **Clock** | Punch allowed → local queue → Syncing/Synced | Location required; geofence outside does **not** block; device blocked hard-gates |
| **Attendance** | Cache-first month list | Edit/add needs network (no queue) |
| **Alerts** | Cached/local items | Approve/reject needs network |
| **More** | Profile/devices cache; reminders local; leaves apply queues | Photo upload needs network; device register needs network |

## iOS unit tests (ran)

**TEST SUCCEEDED** — suites:

- `ClockToastEventTests` (success/sync/offline copy + geofence copy)
- `GeofenceHelperTests` (inside/outside radius, known office labels)
- `ClockSessionTests` (session transitions / local persist)
- `TrustedTimeTests` (monotonic punch time)
- `AttendancePayloadTests` (API shape / day classification)
- `LeaveStatusTests` (parse / apply body)

## iOS live / code verification

| # | Scenario | Expected (Flutter) | iOS result |
|---|----------|-------------------|------------|
| 1 | Offline banner when authenticated | Yellow `No internet connection` | **Implemented** — `OfflineBanner` on `EmployeeTabView` via `NetworkMonitor.isEffectivelyOnline` |
| 2 | Offline toast once per outage | `Internet not available` | **Implemented** — toast overlay on tabs |
| 3 | API when offline | `No internet connection.` | **Pass** — `APIError.offline` + unit test |
| 4 | Clock punch offline | Save local + `Saved offline. Will sync when online.` | **Pass** (code path in `ClockViewModel`) |
| 5 | Sync copy | Syncing / Synced / Sync failed | **Pass** (unit tests) |
| 6 | Reconnect flush queue | Sync when network returns | **Implemented** — `NetworkMonitor.onConnectivityChanged` → `sync.syncPendingData` + leaves load |
| 7 | Geofence outside | Label only, punch allowed | **Pass** (unit + `ClockViewModel` does not block) |
| 8 | Location denied | Block punch | **Pass** — `Location permission not granted` |
| 9 | Attendance list offline | Show month cache | **Pass** (`AttendanceOfflineStore`) |
| 10 | Attendance edit offline | No queue / fails | **Known gap** vs ideal; matches Flutter (no edit queue) |
| 11 | Alerts offline | Show cached cards | **Pass** (Keychain/local store) |
| 12 | Leaves apply offline | Queue + `Saved offline…` | **Pass** (`LeavesViewModel`) |
| 13 | Profile photo offline | Mutation fails | **Pass** (API throws offline) |
| 14 | Devices offline | Cached list; register needs net | **Pass** (`DeviceOfflineCache`) |
| 15 | Reminders offline | Fully local | **Pass** |
| 16 | Device blocked | Hard gate screen | **Pass** (`DeviceBlockedScreen`) |
| 17 | `-force_offline` launch | Forces offline monitor | **Pass** — installed + launched (screenshot `01_force_offline_launch.png`; banner visible after login → tabs) |

## Gaps still vs Flutter (lower priority)

- Attendance change-request still not queued offline (same as Flutter).
- Profile photo upload not queued.
- Device register/delete not queued.
- Simulator `simctl privacy grant notifications` still restricted on some runtimes (unrelated).

## How to re-test live

1. Log in on simulator.
2. Relaunch with `-force_offline` **or** Xcode → Debug → Simulate Network Link Condition → 100% Loss.
3. Confirm yellow banner + red toast once.
4. Clock → Check In → expect local event + offline toast; leave Apply → offline save.
5. Clear force / restore network → expect Syncing/Synced (or foreground app).
