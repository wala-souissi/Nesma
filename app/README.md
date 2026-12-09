# NESMA – نسمة الصابة الذكية (mobile app)

Flutter Android app for the NESMA smart harvest cart: a **farmer** space
(dashboard, daily harvest, publications, cart connection, profile) and a
**buyer** space (catalogue with search/filters, call the farmer, profile).
Arabic (Tunisian) by default, RTL, Tajawal font bundled.

## Run

```bash
flutter pub get
flutter emulators --launch SANAD_Pixel   # or plug in an Android phone
flutter run                              # Firebase + real cart over Bluetooth
flutter run --dart-define=NESMA_DEMO=true  # demo data, no Firebase
flutter run --dart-define=NESMA_CART=mock  # Firebase + virtual test cart
```

The **test cart** (`NESMA_CART=mock`) has no Bluetooth. It is a virtual ESP32
driven from a panel on the "الشاريو" tab (3 product buttons, +kg, TARE,
FINISH, "in range" switch). It follows the real protocol, so what you harvest
with it is really saved and published.

The **real cart** link (`lib/services/cart/ble_cart_link.dart`,
flutter_blue_plus) needs a real Android phone: the emulator has no
Bluetooth. Android asks for the "Nearby devices" permission at the first
scan. flutter_blue_plus is free for personal, educational and nonprofit use;
a for-profit product needs its commercial licence (only that file depends on
it).

Demo accounts (demo mode only, password `demo1234`):

| Role   | Email              |
|--------|--------------------|
| Farmer | salma@nesma.demo   |
| Buyer  | karima@nesma.demo  |

Free cart IDs for registering a new demo farmer: `NESMA-CART-0143` … `0145`.
The dashed **⏩ نهار زايد** button in the header moves the clock one day
forward to test the 7-day label expiry.

```bash
flutter analyze
flutter test
```

## Firebase

- Auth: email + password. Firestore: `users`, `harvests`, `labels`, `carts`.
- Rules: `firestore.rules` · indexes: `firestore.indexes.json`.
- Carts are registered by the admin in the console:
  `carts/NESMA-CART-XXXX` with `cartId` (string) and `ownerId` (null).
- Label expiry (Spark plan): the catalogue only queries `expiresAt > now`
  (server-corrected clock) and each farmer's app deletes her expired labels;
  the rules allow that delete only once the label is expired by server time.

```bash
# security rules tests (local emulator, needs Java: Android Studio's JBR works)
cd firebase/tests && npm install && npm test
# deploy rules + indexes
firebase deploy --only firestore:rules,firestore:indexes
```

## Structure

```text
lib/
  app/            app.dart (providers + RootGate), app_config.dart, theme/
  l10n/           app_strings.dart (all UI text, ready for ARB/localisation)
  models/         AppUser, HarvestRecord, HarvestLabel
  data/           repository interfaces (auth, harvest)
    firebase/     Firebase Auth + Firestore implementation, mappers, errors
    demo/         in-memory demo implementation + sample data (demo only)
  services/       AppClock (expiry time source), PhoneLauncher (tel: dialer)
    cart/         BLE config (UUIDs), JSON protocol, CartLink, test cart,
                  session tracker (dedupe), pending sessions (offline)
  features/
    authentication/   welcome, login/register, SessionController
    farmer/           onboarding, dashboard, daily_harvest, publications,
                      cart_connection, profile (+ season products)
    buyer/            catalogue (filter, label card), profile
    shared_screens/   edit profile
  shared/         constants (label rules, product catalogue), utils, widgets
```

State management: **Provider** (`ChangeNotifier` controllers +
`StreamProvider` for repository streams).

## Stages

1. ✅ UI + navigation on demo data
2. ✅ Firebase Auth + Firestore + rules + label expiry cleanup
3. BLE link to the ESP32 cart
   - ✅ protocol (`docs/cart_ble_protocol.md`), test cart, FINISH → one label,
     duplicates, offline queue
   - ✅ real Bluetooth link (`flutter_blue_plus`), builds and runs; not yet
     tested against hardware
   - ✅ ESP32 firmware written and compiled (TSYP 14/code/esp32_1_cart, esp32_2_follow): not yet tested on the real boards

Design reference: `نسمة – الصابة الذكية.html`.
