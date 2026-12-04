# SSK Cargo / Gadidost

Two Flutter apps that share one codebase. Each is published separately on the Play Store.

| Folder | App | Who it is for | Android app ID |
| --- | --- | --- | --- |
| `gadidost-client/` | **Gadidost** | Customers who book trucks | `com.gadidost.play` (the existing listing) |
| `gadidost-driver-broker/` | **Gadidost Partner** | Drivers / lorry owners and brokers | `com.gadidost.partner` (new listing) |
| `gadidost-core/` | not an app | Code both apps use | – |

Both apps talk to the same backend. An account can only sign in to its own app:
a driver or broker who opens Gadidost is told to use Gadidost Partner, and the
other way round.

## Layout

```
ssk/
├── pubspec.yaml               workspace: lists the three folders below
├── pubspec.lock               one lockfile, so both apps use identical package versions
├── gadidost-core/             shared Dart package (gadidost_core)
│   ├── lib/app/               app shell (push, sockets, session), AppVariant
│   ├── lib/router/            appRouterProvider (each app plugs its own router in)
│   ├── lib/network/ services/ providers/ theme/ utils/ widgets/ kyc/ config/
│   ├── lib/features/          auth, chat, shared, splash, onboarding, part_load,
│   │                          booking (models + flow widgets), finance, fleet, requests
│   ├── lib/l10n/              English + Hindi strings (app_en.arb, app_hi.arb)
│   ├── lib/fonts/             Inter
│   └── assets/                images used by shared code
├── gadidost-client/           Flutter app (gadidost_client)
│   ├── lib/main.dart          AppVariant.client + client router
│   ├── lib/router/client_router.dart
│   ├── lib/screens/ widgets/  customer-only screens
│   ├── assets/                customer-only images
│   └── android/ ios/ web/ …   native projects
├── gadidost-driver-broker/    Flutter app (gadidost_driver_broker)
│   ├── lib/main.dart          AppVariant.driverBroker + driver/broker router
│   ├── lib/router/driver_broker_router.dart
│   ├── lib/features/driver/ broker/ gps_tracking/ part_load/
│   ├── lib/core/ widgets/     driver/broker-only helpers
│   ├── assets/                driver/broker-only images
│   └── android/ ios/          native projects
├── design-and-store-assets/   store screenshots and images no app uses (not bundled)
├── docs/                      API, driver and product notes
└── archive/                   older snapshots, not part of either app
```

Where code goes:
- Used by only one app → that app's folder.
- Used by both apps → `gadidost-core`.
- An app never imports from the other app. The pubspecs make that impossible:
  each app depends only on `gadidost_core`.

Assets in `gadidost-core/assets` are referenced as
`'packages/gadidost_core/assets/...'`. Assets inside an app are referenced as
`'assets/...'`.

## Run

```bash
flutter pub get
```

```bash
cd gadidost-client && flutter run
```

```bash
cd gadidost-driver-broker && flutter run
```

## Test and analyze

Run these inside each of the three folders:

```bash
flutter analyze
```

```bash
flutter test
```

`test/app_split_test.dart` in each app checks the split: the client app has no
driver/broker screens, the driver/broker app has no client screens, and each
accepts only its own roles.

## Gadidost Partner setup status

Done (December 4, 2026):
- **Firebase** (project `gadidosti-68f19`): Android app `com.gadidost.partner`
  with debug and upload SHA-1/SHA-256, plus iOS app `com.gadidost.partner`.
  `google-services.json`, `GoogleService-Info.plist` and
  `lib/firebase_options.dart` are in `gadidost-driver-broker/`.
- **Google sign-in** (project SSK Logistics): Android OAuth clients
  "Gadidost Partner (upload key)" and "Gadidost Partner (debug key)".
- **Google Maps**: nothing needed. The Maps key has no app restriction.

Still to do:
1. **DigiLocker App Link**: the backend must serve the new
   `assetlinks.json`. See [docs/release/digilocker-app-link.md](docs/release/digilocker-app-link.md).
2. **Play Console**: create the Gadidost Partner app, then add its
   *App signing key* fingerprints to Firebase, to a new OAuth client and to
   `assetlinks.json` (same doc).
3. **Google sign-in publishing**: the OAuth consent screen in SSK Logistics
   is in *Testing* with no test users, so Google sign-in only works for
   test users in **both** apps. Complete Branding and publish it.
4. **Signing**: `gadidost-driver-broker/android/key.properties` and
   `upload-keystore.jks` are local copies of the client's upload key (both
   git-ignored). Play accepts the same upload key for a second app.
5. **Store listing**: launcher icon and screenshots
   (`design-and-store-assets/Store Publishing/Driver`).

## Notes

- The archived folders are not part of either app.
- Keep new product or API documentation in `docs/`.
