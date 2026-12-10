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
2. Set up the weighing (section 4: zero, then one known mass), then test the harvest flow (section 5). Power up with the cart **empty**.
3. **ESP32 #2** alone: check the sensors (section 6).
4. Link the boards and test the following (section 7).
5. Phone: install `application/dist/nesma.apk` (real Bluetooth), sign in as the farmer (section 8).

If one part is missing (SD, RTC, BLE, VL53L0X) the Serial monitor says so and the rest keeps running (with `USE_VL53L0X 1`, the cart does not *move* without the VL53L0X, see below).

## 4. Weighing with the load cell (HX711)

The cart weighs with a load cell and an HX711, filtered (trimmed mean of 20 samples) and calibrated with a known mass.

1. Upload `esp32_1_cart`. The LCD shows `NOT CALIBRATED` until the first calibration.
2. Open the serial monitor (115200, line ending **Newline**). Cart **empty**: send `t` (or press TARE with nothing selected). Wait for `ZERO ok`.
3. Put a known mass on the cart, for example 1 kg, and send `c1000`. Wait for `CALIBRATED`.
4. Optional but better: `c2000` with 2 kg. Straight lines are drawn between the points (3 points at most).
5. Check: take the mass off (the LCD returns to 0.00 kg), put it back (it shows the right weight).

The calibration is saved in NVS (namespace `scale2`) and survives power cycles. Zero the empty cart before each session. `p` prints the details, `r` erases the calibration.

When a load is taken off, its last settled weight is kept for the selected vegetable.

If the display never settles, raise `MOVE_G` in `config.h`.

## 5. Weighing and harvest flow (ESP32 #1)

Order for each item: **vegetable button → put the item → wait until the weight stops → take it off (or TARE)**. FINISH once at the end.

LCD, two lines: `Select Veg:` / `Weight: 0.00 kg`. A `*` at the end of line 1 means the phone is connected.

| Button | Action |
|---|---|
| TOMATO / PEPPER / ONION | line 1 = vegetable, weight restarts at 0.00 kg. The previous vegetable's weight is **banked**. |
| TARE (vegetable active) | `Taring...`, the shown weight is banked, the display returns to 0.00 kg, same vegetable. |
| TARE (nothing selected) | re-zeros the empty scale (`IDLE_TARE_REZERO`). Do this with the cart **empty**. |
| item taken off | its weight is **banked** for the vegetable, the display returns to 0.00 kg. |
| FINISH | saves **every banked vegetable** (one row in `/harvest.csv` and one `load` to the phone each) and closes the harvest (row in `/sessions.csv`, `finish` to the phone: the app makes the label). LCD: `Tomato completed` and its weight (one screen per vegetable), then `Sent to app` (or `Saved, no phone`) and the total, then `Select Veg:`. |

Every action waits up to 6 s for a settled weight; nothing blocks.
`ONE_PRESS_FINISH 0` in `config.h` brings back the two-press version (first FINISH saves, second closes).

## 6. Test 1: ESP32 #2 alone

1. Upload, open the serial monitor. Expect `VL53L0X: disabled in config.h` (or `VL53L0X: ok` with `USE_VL53L0X 1`), state `SEARCH`, RGB **blue**.
2. Power the IR tag (Uno + power bank) and point it at the receivers. The 200 ms status line shows
   `IR L=.. C=.. R=..`: a good signal is about 20-27 edges per 100 ms, state becomes `FOLLOW` (green). The tag sketch is `code1/ir_tag_uno/`.
3. Cover the tag: after about 0.7 s the state returns to `SEARCH`.
4. Put a hand 30 cm from an HC-SR04: `OBSTACLE`, red LED on, RGB red. Move away (> 55 cm): it resumes. The BOOT button pauses and restarts the following.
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
5. FINISH: the LCD says `Tomato completed`, `Sent to app`, then `Label published` when the app has published; the label shows the farmer's name, the vegetables with their weights and the total.
6. **No phone:** disconnect, harvest, FINISH: `Saved, no phone`, `sent=0` in `/sessions.csv`. Reconnect: the session is sent and published automatically, `sent` becomes `1`.
7. Power-cycle the cart before reconnecting: the session is rebuilt from the SD card (`Restored from SD: ...`).

## 9. Test status

Confirmed on the cart: wheels and L298N, the link between the two boards, the load cell calibration, the Bluetooth connection to the app, and the IR tag following.

Checked on a PC only, not yet on the cart: the filtering and banking of the weight with noise and vibration, the TARE / FINISH flow in this version, the UART checksum, and the obstacle and tag-lost stops.

Still to check on the cart: the LCD screens of this version, the restore from the SD card after a restart, the RTC time sync with the phone, and the weighing accuracy over a full day.

Known limits: a session keeps at most 24 loads in RAM for resend (all are on the SD card); without an SD card, pending sessions are lost at a reset. Weigh with the cart stopped: the motors shake the load cell.
