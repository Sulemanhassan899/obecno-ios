# Obecno Employee (Native iOS / SwiftUI)

Standalone SwiftUI employee client for Obecno. Matches the Flutter/Android employee side against `https://app.obecno.com/api/v1`.

## Requirements

- Xcode 16+ / iOS 17+
- Apple Silicon or Intel Mac

## Open & run

```bash
cd obecno-ios-employee
open ObecnoEmployee.xcodeproj
```

Select an iPhone simulator and Run.

Regenerate the Xcode project after adding Swift files:

```bash
python3 scripts/generate_xcodeproj.py
```

## Architecture

- `App/` — entry, router, DI (`AppEnvironment`)
- `Features/` — Launch, Auth, Clock, Attendance, Leaves, Alerts, More, Join
- `Core/` — networking, Keychain, SQLite punch queue, Core Location geofence, design system
- `ObecnoEmployeeTests/` — domain/unit parity tests
- `QA/` — parity checklist + report

## Parity

See [QA/PARITY_REPORT.md](QA/PARITY_REPORT.md) after Phase 7–8 testing.
