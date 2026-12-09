# Nesma

A low-cost, person-following harvest cart with on-cart weighing and automatic
digital harvest labels, designed for women agricultural workers in Tunisia.
Built for the **TSYP14 Women and Rural Agriculture Innovation Challenge**
(IEEE Tunisia). Primary track: Track 1, low technological automation.

## The problem
Women carry crates by hand along the rows, have no reliable record of what
they harvest, and sell through intermediaries who set the price. Nesma tackles
the three together: it **carries** the harvest, **weighs and records** every
load in the field (even offline), and turns the session into a **label** that
buyers can see and use to call the producer directly.

## How it works
1. The worker wears a coded IR tag. The cart follows her and stops safely.
2. She picks a vegetable button; each load is weighed once and added to a total.
3. FINISH closes the session and saves it to the microSD card.
4. The cart sends the session to the phone app over Bluetooth Low Energy (it is
   kept on the card until the app confirms, so nothing is lost out of range).
   The app builds the harvest label (worker name, vegetables, weights, total,
   date) and publishes it for buyers, who can call the producer directly.

Two ESP32 boards keep motion and safety separate from weighing, storage and
Bluetooth, so a phone or SD problem can never delay a motor stop.

## Repository layout
| Path | Content |
|------|---------|
| `app/` | Flutter app (Arabic, Tunisian): farmer and buyer spaces, Firebase, Bluetooth link to the cart |
| `firmware/esp32_1_cart/` | ESP32 #1: weighing, buttons, LCD, RTC, SD, Bluetooth, motor driver |
| `firmware/esp32_2_follow/` | ESP32 #2: IR tag following, obstacle sensors |
| `firmware/PROTOCOL.md`, `firmware/README.md` | UART and Bluetooth protocols; libraries, upload and test steps |
| `docs/report/` | Phase 1 technical report (PDF) |
| `docs/hardware/` | Wiring diagrams |
| `docs/media/` | 3D simulation video |
| `docs/handoff.md` | Full project context, pinout, roadmap |

## Running the app
`app/google-services.json` and `app/lib/firebase_options.dart` (the Firebase
client configuration) are not committed. Create them for your own Firebase
project with `flutterfire configure`, then see `app/README.md`.
