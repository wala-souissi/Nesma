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
| VL53L0X (**Pololu**) | #2 | front distance. Not the Adafruit one: it fails to start on our sensor (error -6) |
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
2. Set up the weighing (section 4: zero, then one known mass), then test the harvest flow (section 5). Power up with the cart **empty**. To try the flow before calibrating, use the demo mode (section 9).
3. **ESP32 #2** alone: check the sensors (section 6).
4. Link the boards and test the following (section 7).
5. Phone: install `application/dist/nesma.apk` (real Bluetooth), sign in as the farmer (section 8).

If one part is missing (SD, RTC, BLE, VL53L0X) the Serial monitor says so and the rest keeps running (with `USE_VL53L0X 1`, the cart does not *move* without the VL53L0X, see below).

## 4. Weighing with the load cell (HX711)

The cart weighs with a load cell and an HX711, filtered (trimmed mean of 12 samples) and calibrated with a known mass.

1. In `esp32_1_cart/config.h`, set `DEMO_SIMULATED_WEIGHT` to **0** and upload. (The file currently ships with `1`, the demo mode of section 9.)
2. Open the serial monitor (115200, line ending **Newline**). Cart **empty**: send `t` (or press TARE with nothing selected). Wait for `ZERO ok`.
3. Put a known mass on the cart, for example 1 kg, and send `c1000`. Wait for `CALIBRATED`.
4. Optional but better: `c2000` with 2 kg. Straight lines are drawn between the points (3 points at most).
5. Check: take the mass off (the LCD returns to 0.00 kg), put it back (it shows the right weight).

The calibration is saved in NVS (namespace `scale2`) and survives power cycles. Zero the empty cart before each session. `p` prints the details, `r` erases the calibration.

Press TARE or FINISH **before** taking the load off, so its weight is saved.

If the display never settles, raise `STABLE_G` in `config.h` to 6.

## 5. Weighing and harvest flow (ESP32 #1)

Order for each item: **vegetable button → put the item → wait until the weight stops → take it off (or TARE)**. FINISH once at the end.

LCD, two lines: `Select Veg:` / `Weight: 0.00 kg`. A `*` at the end of line 1 means the phone is connected.

| Button | Action |
|---|---|
| TOMATO / PEPPER / ONION | line 1 = vegetable, weight restarts at 0.00 kg. The previous vegetable's weight is **banked**. |
| TARE (vegetable active) | `Taring...`, the shown weight is banked, the display returns to 0.00 kg, same vegetable. |
| TARE (nothing selected) | re-zeros the empty scale (`IDLE_TARE_REZERO`). Do this with the cart **empty**. |
| item taken off (demo mode) | its weight is **banked** for the vegetable, the display returns to 0.00 kg. |
| FINISH | saves **every banked vegetable** (one row in `/harvest.csv` and one `load` to the phone each) and closes the harvest (row in `/sessions.csv`, `finish` to the phone: the app makes the label). LCD: `Harvest sent` (or `Harvest saved` without a phone), each final weight, the total, then `Select Veg:`. |

Every action waits up to 1.5 s for a settled weight; nothing blocks.
`ONE_PRESS_FINISH 0` in `config.h` brings back the two-press version (first FINISH saves, second closes).

## 6. Test 1: ESP32 #2 alone

1. Upload, open the serial monitor. Expect `VL53L0X: disabled in config.h` (or `VL53L0X: ok` with `USE_VL53L0X 1`), state `SEARCH`, RGB **blue**.
2. Power the IR tag (Uno + power bank) and point it at the receivers. The 200 ms status line shows
   `IR L=.. C=.. R=..`: a good signal is 20-40 edges per 100 ms, state becomes `FOLLOW` (green).
3. Cover the tag: after 1 s the state returns to `SEARCH`.
4. Put a hand 30 cm from a side sensor: `OBSTACLE`, red LED on, RGB red. Move away (> 45 cm): it resumes.
5. Only with `USE_VL53L0X 1`: hand at 35 cm in front: `HOLD` (yellow). Above 50 cm it moves again.
6. With `USE_VL53L0X 0` (default now) the front is always "clear" (`F=999`). To check the sensor alone, use `test_i2c_scan/` and `test_vl53l0x/`. With `USE_VL53L0X 1` and no sensor the cart stays in `ERROR` (red blinking) **on purpose**: a missing sensor must stop the cart.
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
5. FINISH: the LCD says `Harvest sent`, then `Label published` when the app has published; the label shows the farmer's name, the vegetables with their weights and the total.
6. **No phone:** disconnect, harvest, FINISH: `Harvest saved`, `sent=0` in `/sessions.csv`. Reconnect: the session is sent and published automatically, `sent` becomes `1`.
7. Power-cycle the cart before reconnecting: the session is rebuilt from the SD card (`Restored from SD: ...`).

## 9. Demo mode (generated weight, real load detection), for trying the flow without calibration

Active when `DEMO_SIMULATED_WEIGHT` is **1** in `esp32_1_cart/config.h` (current value).

**The load cell still tells WHEN something is on the cart. Only the weight NUMBER is generated.** There is no calibration.

1. **Power up with the cart EMPTY** (LCD `keep cart empty` for about 2 s). If something was on it, empty the cart and press EN.
2. **Nothing placed, or no vegetable selected:** `0.00 kg`, and it stays there.
3. **An item is placed:** after about 0.5 s the weight grows in steps of 20-90 g, one every 1.2-2.6 s, up to a random value between 100 and 500 g, then stays there.
4. **Another item on top:** the weight grows again by a new random value.
5. **The item is taken off:** the weight that was shown is saved for the vegetable, the display returns to `0.00 kg`. Taking it off while the weight still grows saves only what was shown.
6. **TARE / other vegetable / FINISH:** saved, `0.00 kg`, and it stays there until a **new** item is placed, even if the old one is still on the cart.
7. A knock shorter than 0.25 s is ignored, and a slow drift is followed automatically.

Everything else (SD card, RTC, Bluetooth to the app, motors) behaves exactly as with a real scale. Serial prints `[DEMO] item placed ...`, `[DEMO] simulated weight: ... g` and `[DEMO] item taken off ...`. Send `p` to see the reference and the current change in raw counts.

Every CSV row has `source = SIMULATED`, and Bluetooth `load` messages carry `"sim":true`. **Never present these numbers as measurements.** The app does not show the `sim` marker, so a label published from a demo harvest looks like a real one.

**Tuning** (all in `config.h`): if a light object is not detected, lower `PRESENCE_ON_COUNTS` (default 6000, about 20 g on a 5 kg cell at 3.3 V); if it triggers by itself, raise it. `SIM_*` set the target range, step size and speed.

To use the real load cell instead, set `DEMO_SIMULATED_WEIGHT` to 0, upload, and calibrate (section 4).

## 10. What was NOT tested on real hardware

Everything here compiles (all combinations of `ENABLE_BLE`, `ENABLE_MOTORS`, `DEMO_SIMULATED_WEIGHT`), and three pieces were run **on a PC**: the UART line parser/checksum between the two boards, the harvest state machine (banking, TARE, FINISH, pending, ack) against a fake scale, and the demo presence logic against a scripted load-cell signal (placing, removing, adding, a knock, drift). The **app** was tested with a virtual cart following the same protocol (25 automated tests, and on an emulator against Firebase).

Not run on the real boards or cart, so expect to tune and debug:

- the whole firmware on the ESP32 boards (no board was connected during development);
- the **real Bluetooth connection** ESP32 ⇄ phone (scan by name, MTU, notifications, replay, long writes);
- the HX711 on your load cell: in demo mode the **presence thresholds** (`PRESENCE_ON_COUNTS`, `_OFF_COUNTS`) are a guess and must be checked with your cell; with `DEMO_SIMULATED_WEIGHT 0` also the filtering and calibration;
- SD card writing in the final wiring, the CSV rewrite at `ack`, the restore after a restart;
- RTC and the phone time sync (`TZ_OFFSET_SEC` is UTC+1);
- IR detection with the new emitter, the steering direction/gain, VL53L0X, HC-SR04 (echo level shifting is still a hardware to-do), and all L298N / motor settings (`MOTOR_MIN_DUTY`, ramps, inversion);
- the two-board UART link and the 300 ms fail-safe.

Known limits: a session keeps at most 24 loads in RAM for resend (all are on the SD card); without an SD card, pending sessions are lost at a reset; with the real scale (`DEMO_SIMULATED_WEIGHT 0`) unloading the cart *before* pressing TARE/FINISH lowers the weight that is banked (in demo mode it is kept).
