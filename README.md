# 🚌 Palawan BusTrack

**A smart transit system for Palawan** — live bus tracking, seat reservation, and fleet management in a single Flutter app with three role-based portals.

![Flutter](https://img.shields.io/badge/Flutter-stable-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.13+-0175C2?logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%2B%20Firestore-FFCA28?logo=firebase&logoColor=black)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Web-3DDC84?logo=android&logoColor=white)

---

## Overview

Palawan BusTrack replaces the "wait at the terminal and hope" experience of provincial bus travel with a live map, advance seat booking, and a dispatch console for operators.

Passengers see where their bus actually is. Drivers broadcast their location and manage their manifest. Administrators watch the whole fleet, review trip logs, and pull reports.

```
Passenger  ──▶  Live map · book a seat · ETA · ticket
Driver     ──▶  Broadcast location · seat editor · passenger manifest
Admin      ──▶  Fleet map · buses · logs · analytics reports
```

---

## Portals

| Role | Screen | What it does |
| --- | --- | --- |
| **Passenger** | Dashboard | Trips, tickets, fare summary |
| | Live Map | Real-time bus positions on Google Maps |
| | Seats | Pick and reserve a seat, with discount handling |
| | My Tickets | Active and past reservations |
| **Driver / Crew** | Route | Broadcast position along the assigned route |
| | My Bus | Vehicle details, capacity, status |
| | Seats | Seat editor — configure the layout for the bus |
| | Bookings | Passenger manifest, check-in, booking details |
| **Admin** | Map | Fleet-wide live map monitor |
| | Overview | Daily stats and activity |
| | Buses | Fleet registry — add, edit, assign |
| | Logs | Trip and system audit trail |
| | Reports | Export trip data to Excel |

Shared: login, terms gate, settings, legal.

---

## Tech stack

| Layer | Choice |
| --- | --- |
| Framework | Flutter (stable), Dart SDK `^3.13.3` |
| Auth | `firebase_auth`, `google_sign_in` |
| Data | `cloud_firestore` |
| Maps | `google_maps_flutter` |
| Location | `geolocator`, `geocoding`, `permission_handler` |
| State | `provider` |
| Config | `shared_preferences`, `flutter_native_splash`, `flutter_launcher_icons` |
| Reporting | In-house XLSX writer (`lib/utils/xlsx_writer.dart`) |

---

## Getting started

### Prerequisites

- Flutter stable (`flutter --version` → 3.13+) — [install](https://docs.flutter.dev/get-started/install)
- JDK 17 (required by the Android Gradle build)
- A Firebase project with **Authentication** and **Firestore** enabled
- A Google Maps API key with **Maps SDK for Android** enabled

### 1. Clone and install

```bash
git clone https://github.com/jmlogado-design/palawan_bustrack.git
cd palawan_bustrack
flutter pub get
```

### 2. Configure Firebase

`lib/firebase_options.dart` **is committed** so that CI and other machines can build. If you are wiring this to your own Firebase project, regenerate it:

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

Place `google-services.json` in `android/app/`. It is **gitignored** — each developer supplies their own.

### 3. Add your Maps API key

The key is read from `android/local.properties` at build time and injected into `AndroidManifest.xml` — it is never committed:

```properties
# android/local.properties
sdk.dir=C:\\Users\\<you>\\AppData\\Local\\Android\\sdk
flutter.sdk=C:\\src\\flutter
MAPS_API_KEY=AIzaSy...
```

`android/app/build.gradle.kts` resolves it in this order:

1. `MAPS_API_KEY` in `android/local.properties` ← recommended
2. `mapsApiKey` in `android/key.properties`
3. a hard-coded fallback

> ⚠️ **The hard-coded fallback should be removed.** Set `MAPS_API_KEY` locally and delete that default so a missing key fails loudly instead of silently shipping a shared credential.

### 4. Run

```bash
flutter run --release -d <device-id>
```

Web:

```bash
flutter run -d chrome
```

> Note: `firebase_options.dart` currently defines **Android and Web only**. iOS, macOS, Windows and Linux throw `UnsupportedError` by design — run `flutterfire configure` for those platforms if you need them.

### 5. Release signing (optional)

Create `android/key.properties` (gitignored — never commit it):

```properties
storeFile=upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Then `flutter build appbundle --release`.

---

## Project structure

```
lib/
├── config/
│   └── theme.dart              # Colours, gradients, typography, spacing, fare constants
├── models/
│   ├── bus_model.dart
│   └── reservation_model.dart
├── screens/
│   ├── app_shell.dart          # Tab pager; map tabs opt out of swipe (swipeAllowed: false)
│   ├── login_screen.dart
│   ├── terms_gate_screen.dart
│   ├── admin/                  # admin_home, map_monitor_tab, buses_tab, logs_tab
│   ├── driver/                 # driver_home, driver_route_tab, my_bus_tab,
│   │                           # seat_editor_screen, bookings_tab, booking_details_page
│   ├── passenger/              # passenger_home, dashboard_tab, tracker_tab
│   └── settings/legal_screen.dart
├── services/
│   ├── auth_service.dart
│   ├── firestore_service.dart
│   ├── location_service.dart
│   ├── passenger_location_service.dart
│   ├── eta_service.dart
│   └── trip_broadcast.dart
├── utils/
│   ├── palawan_routes.dart     # Route + barangay definitions
│   ├── report_xlsx.dart        # Excel report generation
│   ├── xlsx_writer.dart
│   ├── analytics.dart
│   ├── demo_seed.dart
│   └── short_id.dart
├── widgets/                    # app_header, bus_card, map_markers,
│                               # barangay_picker, report_charts
└── main.dart
```

### Design tokens

Business rules live in `lib/config/theme.dart` alongside the visual system:

```dart
const double kBaseFare      = 20.0;   // base fare, PHP
const double kDiscountRate  = 0.20;   // 20% discount (student / senior / PWD)
const int    kMaxStrikes    = 3;      // no-show strikes before booking block
const int    kDefaultCapacity = 30;   // seats per bus
```

---

## Testing

```bash
flutter test
```

The suite is organised by development round (`test/round27_test.dart`, `round30_test.dart`, …) and covers widget behaviour, fare computation, and theme contrast against WCAG AA.

```bash
flutter analyze          # static analysis
dart format lib test     # formatting
```

---

## Continuous integration

`.github/workflows/flutter-ci.yml` runs on every push and pull request to `main`:

| Job | What it does |
| --- | --- |
| **Analyze & Test** | `flutter pub get` → format check → `flutter analyze` → `flutter test` |
| **Build Web** | `flutter build web --release`, uploads the artifact |
| **Build Android** | Debug APK (no signing secrets needed in CI), uploads the artifact |

Format and analyze steps are non-blocking for now — tighten them to hard failures once the tree is clean.

---

## Security notes

This is a client-side app, so its Firebase config is public by design. **Security depends entirely on Firestore rules, not on hiding keys.**

- Firestore rules should be deny-by-default, with narrow per-collection allows.
- Enable **Firebase App Check** — it is the strongest defence for a publicly distributed client.
- Never commit `google-services.json`, `key.properties`, `*.jks`, or `android/local.properties`. All four are gitignored.

To verify nothing sensitive is tracked:

```bash
git ls-files | grep -Ei "google-services|\.jks|keystore|key\.properties|local\.properties"
```

---

## Roadmap

- [ ] Tighten `flutter analyze` to a blocking CI step
- [ ] Remove the hard-coded Maps API key fallback
- [ ] Add screenshots
- [ ] Add MIT license
- [ ] Move the `README_*.txt` / `RELEASE_*.txt` round notes into `docs/` or GitHub Releases

---

## License

No license has been chosen yet, which means **all rights reserved** by default. Add an [MIT license](https://choosealicense.com/licenses/mit/) if you want others to reuse this code.

---

<p align="center"><em>Built for Palawan.</em></p>
