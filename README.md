# Nesma firmware

Firmware for **Nesma**, a low-cost person-following harvest cart with on-cart
weighing and digital harvest labels (TSYP14 Women and Rural Agriculture
Innovation Challenge).

| Folder | Board | Job |
|--------|-------|-----|
| `esp32_weighing/` | ESP32 #2 | HX711 weighing, LCD, buttons, microSD, RTC, Wi-Fi sync |
| `esp32_motion/` | ESP32 #1 | IR person following, obstacle stop, E-stop, motors |
| `docs/handoff.md` | | Full project context, pinout, roadmap |

The two boards are separate on purpose: a Wi-Fi or SD problem must never
delay a motor stop.

## Build

Each folder is an Arduino sketch (folder name = main `.ino` name). Open it in
Arduino IDE, board **ESP32 Dev Module**, serial monitor 115200 baud.
Edit in VS Code, compile and upload from Arduino IDE.

Libraries: `HX711` (bogde), `LiquidCrystal_I2C`.

## Rules

- All pins live in `esp32_weighing/pins.h`; change them there only.
- Wi-Fi credentials go in `secrets.h`, which is git-ignored.
