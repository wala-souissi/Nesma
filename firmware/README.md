# NESMA cart firmware

Two ESP32 DevKit (30-pin) boards, one sketch each:

| Folder | Board | Job |
|---|---|---|
| `esp32_1_cart/` | **ESP32 #1** | weighing (HX711), 5 buttons, LCD 16x2, RTC DS1307, micro SD, **Bluetooth to the app**, L298N motors (obeys ESP32 #2) |
| `esp32_2_follow/` | **ESP32 #2** | IR tag (3 receivers), 2 HC-SR04 side sensors, VL53L0X front sensor, decides and sends `M,<left>,<right>` |

Protocols (UART, Bluetooth, SD files): [PROTOCOL.md](PROTOCOL.md).
Every tunable value (distances, speeds, timeouts, thresholds, pins) is in the `config.h` of each folder.
`code.ino` / `code_without_ble.ino.bak` in this folder are the older single-board versions; they are replaced by `esp32_1_cart/`.

## 1. Arduino IDE setup

- **Board package:** *esp32 by Espressif* (built and checked with 3.3.12).
- **Board:** `ESP32 Dev Module`. **Partition scheme:** *Default 4MB with spiffs* is enough (ESP32 #1 uses 55 % of the flash, ESP32 #2 24 %). If a future change makes the sketch too big, choose *Huge APP*.
- **Libraries** (Library Manager):

| Library | Used by | Note |
|---|---|---|
| LiquidCrystal I2C (Frank de Brabander) | #1 | LCD, address `0x27` (try `0x3F` in `config.h`) |
| RTClib (Adafruit) + Adafruit BusIO | #1 | DS1307 |
| HX711 | #1 | bogde *or* Rob Tillaart: only the common functions are used |
| NimBLE-Arduino (h2zero) **2.x** | #1 | Bluetooth |
| ArduinoJson **7.x** | #1 | Bluetooth messages |
| Adafruit VL53L0X | #2 | front distance |
| SD, SPI, Wire, Preferences | #1, #2 | come with the ESP32 package |

- Open `esp32_1_cart/esp32_1_cart.ino` (the other tabs open with it) and `esp32_2_follow/esp32_2_follow.ino`.
- Serial monitor: **115200**, line ending **Newline**.
- Both sketches compile with `arduino-cli compile --fqbn esp32:esp32:esp32`.

## 2. Wiring reminders

- Pin maps are in section 3/4 of the brief and at the top of each `config.h`. Only those pins are used.
- **ESP32 #2 GPIO 17 → ESP32 #1 GPIO 34, and a common GND.** One wire, 3.3 V.
- **HC-SR04 ECHO is 5 V** and the ESP32 inputs are 3.3 V: put a divider (1 kΩ from ECHO to the pin, 2 kΩ from the pin to GND) before relying on them. The code tolerates a missing/odd echo ("no echo" = clear), but a 5 V echo can damage the pin.
- SD module: SCK 18, MOSI 17, MISO 35, CS 16, FAT32 card. LCD and RTC share SDA 21 / SCL 19.
- Never power the 5 V pin while USB is connected.
- GPIO 12 and 15 are boot pins: the buttons only pull them to GND, nothing must pull them HIGH at boot.

## 3. Upload order and first start

1. **ESP32 #1** alone, USB connected, motors disconnected or wheels in the air.
2. Calibrate the scale (section 4), then test the harvest flow (section 5).
3. **ESP32 #2** alone: check the sensors (section 6).
4. Link the boards and test the following (section 7).
5. Phone: install `application/dist/nesma.apk` (real Bluetooth), sign in as the farmer (section 8).

If one part is missing (SD, RTC, BLE, VL53L0X) the Serial monitor says so and the rest keeps running (except the cart does not *move* without the VL53L0X, see below).

## 4. Calibrating the scale (once, then after any mechanical change)

Serial commands on ESP32 #1:

| Command | Action |
|---|---|
| `t` | zero the **empty** scale (the same as TARE with no vegetable selected) |
| `c<grams>` | add a calibration point with that mass on the cart, e.g. `c500` (up to 3 points) |
| `p` | print the calibration |
| `r` | erase the calibration |
| `w<name>` | set the worker name by hand (normally it comes from the app) |
| `M,<l>,<r>` | bench motor command |

1. Empty cart: press **TARE** (nothing selected) or send `t`. The LCD shows `NOT CALIBRATED` until the first `c`.
2. Put **500 g** in the middle, wait 3 s, send `c500`.
3. Optional but better: `c1000`, then `c2000`. Straight lines are drawn between the points.
4. It is saved in NVS (namespace `scale2`) and survives power cycles. Zero the empty cart before each session.

If the display never settles, raise `STABLE_G` in `config.h` to 6.

## 5. Weighing and harvest flow (ESP32 #1)

LCD, two lines: `Select Veg:` / `Weight: 0.00 kg`. A `*` at the end of line 1 means the phone is connected.

| Button | Action |
|---|---|
| TOMATO / PEPPER / ONION | line 1 = vegetable, weight restarts at 0.00 kg. The previous vegetable's weight is **banked**. |
| TARE (vegetable active) | `Taring...`, the shown weight is banked, the display returns to 0.00 kg, same vegetable. |
| TARE (nothing selected) | re-zeros the empty scale (`IDLE_TARE_REZERO`). Do this with the cart **empty**. |
| FINISH (vegetable active) | banks the shown weight and saves **every banked vegetable**: one row in `/harvest.csv` each, one `load` to the phone each. Back to `Select Veg:`. |
| FINISH again (nothing selected, at least one vegetable saved) | closes the harvest: row in `/sessions.csv`, `finish` to the phone, LCD `Harvest sent` (or `Harvest saved` if the phone is not connected) + total for 4 s, new session id. |

Every action waits up to 1.5 s for a settled weight; nothing blocks.
If you meant "FINISH again" differently, tell the team before changing `doFinish()` in `harvest.ino`.

## 6. Test 1: ESP32 #2 alone

1. Upload, open the serial monitor. Expect `VL53L0X: ok`, state `SEARCH`, RGB **blue**.
2. Power the IR tag (Uno + power bank) and point it at the receivers. The 200 ms status line shows
   `IR L=.. C=.. R=..`: a good signal is 20-40 edges per 100 ms, state becomes `FOLLOW` (green).
3. Cover the tag: after 1 s the state returns to `SEARCH`.
4. Put a hand 30 cm from a side sensor: `OBSTACLE`, red LED on, RGB red. Move away (> 45 cm): it resumes.
5. Hand at 35 cm in front: `HOLD` (yellow). Above 50 cm it moves again.
6. No VL53L0X wired? Set `USE_VL53L0X 0` in `config.h` to test the IR alone (the front is then "clear"). With `USE_VL53L0X 1` and no sensor the cart stays in `ERROR` (red blinking) **on purpose**: a missing sensor must stop the cart.
7. If the cart would turn **away** from the tag, set `STEER_INVERT 1`.

## 7. Test 2 and 3: motors, then both boards

1. ESP32 #1 alone, **wheels lifted**: type `M,120,120` in its serial monitor. Both wheels turn forward and stop by themselves after 0.3 s. Try `M,-120,-120` (reverse), `M,150,60` (turn).
2. If a wheel turns the wrong way: `INVERT_LEFT` / `INVERT_RIGHT` in `esp32_1_cart/config.h`. If left and right are swapped: `SWAP_SIDES 1`.
3. If the motors hum but do not turn: raise `MOTOR_MIN_DUTY` (default 90 of 255). Motors get about 5.4 V from the L298N.
4. Link GPIO 17 → GPIO 34 and GND. On #1 you should see `Drive: commands received`. Unplug the wire: `no command for 300 ms -> STOP`.
5. Floor test with the tag: the cart follows at about 40-50 cm, stops when the worker stops, stops for a side obstacle, stops when the tag is lost. Tune `SPEED_*` and `STEER_*` in `esp32_2_follow/config.h`.

## 8. Test 4 and 5: harvest, SD and the app

1. Put a FAT32 card in. Serial: `SD: ok`.
2. Do the flow of section 5. `/harvest.csv` and `/sessions.csv` appear on the card (see PROTOCOL.md section 4).
3. App (real Bluetooth build): sign in as the farmer, **Season products** = Tomato, Pepper, Onion **in that order** (the buttons are 1, 2, 3), open **الشاريو**, scan, connect to `NESMA-CART-0142`. The cart's `CART_ID` must be the farmer's cart ID in the app.
4. Serial shows `BLE config: products ... worker "<name>"`; the `*` appears on the LCD.
5. Second FINISH: the LCD says `Harvest sent`, then `Label published` when the app has published; the label shows the farmer's name, the vegetables with their weights and the total.
6. **No phone:** disconnect, harvest, FINISH twice: `Harvest saved`, `sent=0` in `/sessions.csv`. Reconnect: the session is sent and published automatically, `sent` becomes `1`.
7. Power-cycle the cart before reconnecting: the session is rebuilt from the SD card (`Restored from SD: ...`).

## 9. Demo build (simulated weights)

Set `DEMO_SIMULATED_WEIGHT 1` in `esp32_1_cart/config.h`. The load cell is not read; weights grow by themselves after a vegetable is chosen. Serial prints `*** DEMO ... SIMULATED ***`, every CSV row has `source = SIMULATED`, and Bluetooth `load` messages carry `"sim":true`. **Never present these numbers as measurements.**

## 10. What was NOT tested on real hardware

Everything here compiles (all combinations of `ENABLE_BLE`, `ENABLE_MOTORS`, `DEMO_SIMULATED_WEIGHT`), and two pieces were run **on a PC**: the UART line parser/checksum between the two boards, and the harvest state machine (banking, TARE, FINISH, pending, ack) against a fake scale. The **app** was tested with a virtual cart following the same protocol (25 automated tests, and on an emulator against Firebase).

Not run on the real boards or cart, so expect to tune and debug:

- the whole firmware on the ESP32 boards (no board was connected during development);
- the **real Bluetooth connection** ESP32 ⇄ phone (scan by name, MTU, notifications, replay, long writes);
- HX711 filtering and calibration on your load cell; the displayed-weight stability thresholds;
- SD card writing in the final wiring, the CSV rewrite at `ack`, the restore after a restart;
- RTC and the phone time sync (`TZ_OFFSET_SEC` is UTC+1);
- IR detection with the new emitter, the steering direction/gain, VL53L0X, HC-SR04 (echo level shifting is still a hardware to-do), and all L298N / motor settings (`MOTOR_MIN_DUTY`, ramps, inversion);
- the two-board UART link and the 300 ms fail-safe.

Known limits: a session keeps at most 24 loads in RAM for resend (all are on the SD card); without an SD card, pending sessions are lost at a reset; `TARE` with a vegetable active does not move the hardware zero, so unloading the cart *before* pressing TARE/FINISH lowers the weight that is banked.
