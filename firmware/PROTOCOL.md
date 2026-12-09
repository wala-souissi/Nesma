# NESMA protocols (exactly as implemented)

Two links:

1. **UART** ESP32 #2 → ESP32 #1 (drive commands)
2. **Bluetooth LE** ESP32 #1 ⇄ phone app (harvest)

The tag → receivers link is optical (38 kHz IR bursts, no data) and is not
a protocol; see section 3.

---

## 1. UART: ESP32 #2 → ESP32 #1

One wire: ESP32 #2 **GPIO 17 (TX2)** → ESP32 #1 **GPIO 34 (RX2)**, plus common GND. 3.3 V levels, 115200 baud, 8N1. One-way.

```
M,<left>,<right>*<CS>\n
```

| Field | Meaning |
|---|---|
| `M` | drive command |
| `<left>`, `<right>` | integers **-255 … 255**, negative = reverse, `0` = stop |
| `*<CS>` | checksum: XOR of every byte from `M` up to (not including) `*`, written as 2 uppercase hex digits |
| `\n` | end of line (`\r` is ignored) |

Example: `M,150,-90*5D`.

Rules:

- ESP32 #2 sends one line **every 50 ms**, also `M,0,0*..` when stopped (it is the heartbeat).
- ESP32 #1 **rejects** a line with a missing or wrong checksum (`DRIVE_REQUIRE_CHECKSUM`) or values out of range.
- **Fail-safe:** no valid line for **300 ms** → motors stop. They start again at the next valid line.
- ESP32 #1 adds a minimum PWM duty (`MOTOR_MIN_DUTY`) to any command above the dead band (`MOTOR_DEADBAND`), ramps acceleration (`MOTOR_RAMP_UP` per 10 ms) and stops immediately.
- **Bench mode:** the same line typed on the USB serial of ESP32 #1 (`M,120,120`, checksum optional) drives the motors (`BENCH_SERIAL_MOTOR` in `config.h`).
- Left motor = `ENA/IN1/IN2`, right motor = `ENB/IN3/IN4`. `INVERT_LEFT`, `INVERT_RIGHT`, `SWAP_SIDES` in `esp32_1_cart/config.h` fix swapped wires.

## 2. Bluetooth LE: ESP32 #1 ⇄ phone

This is the protocol the NESMA app already implements
(`application/lib/services/cart/cart_protocol.dart`, `cart_ble_config.dart`).
The brief proposed `item` / `session` messages; the app's `load` / `finish`
messages carry the same information, so the app was **not** rewritten to
match the proposal (see "Mapping" below).

### GATT

| Item | Value |
|---|---|
| Advertised name | `CART_ID` in `config.h`, default **`NESMA-CART-0142`** (must start with `NESMA-CART-` and equal the cart ID of the farmer in the app) |
| Service | `4e45534d-4100-4000-8000-000000000001` |
| TX, cart → phone, **NOTIFY** | `4e45534d-4100-4000-8000-000000000002` |
| RX, phone → cart, **WRITE** | `4e45534d-4100-4000-8000-000000000003` |
| MTU | the phone asks 247; messages longer than MTU-3 are sent in chunks (the app joins them) |

- One message = one JSON object, UTF-8, ended by `\n`.
- The name is in the advertisement, the service UUID in the scan response.
- The cart sends **nothing** until the phone enables notifications on TX (that is the last step of the app's connection). Then it sends `hello` and replays what is not acknowledged.
- Advertising restarts by itself after a disconnect. The cart works without any phone.

### Cart → phone

**hello**: right after the phone subscribes
```json
{"type":"hello","cart":"NESMA-CART-0142","fw":"1.0","pending":1}
```
`pending` = closed sessions the phone has not acknowledged. The app disconnects if `cart` is not the farmer's cart.

**load**: one per vegetable, when FINISH (first press) saves it
```json
{"type":"load","session":"0142-000012","seq":1,"product":0,"name":"طماطم","kg":1.700,"ts":1765190000}
```
`product` = button 0 Tomato, 1 Pepper, 2 Onion. `name` = the product name the phone sent in `config` (omitted before the first config; the app then uses the farmer's product for that button). `ts` = unix UTC seconds, omitted if the clock is not set. A `"sim":true` field is added when `DEMO_SIMULATED_WEIGHT` is 1 (the app ignores it).

**finish**: the harvest is closed (FINISH, second press)
```json
{"type":"finish","session":"0142-000012","seq":3,"loads":2,"ts":1765190600}
```
`seq` = `loads` + 1. The app publishes the label only when it holds all `loads`; otherwise it answers `resend`.

**weight_update**: live display value every 500 ms while idle, never saved
```json
{"type":"weight_update","session":"0142-000012","product":1,"kg":0.800}
```
`kg` = the net weight shown on the LCD. `session`/`product` are omitted when nothing is active.

### Phone → cart

| Message | Effect on the cart |
|---|---|
| `{"type":"config","products":["طماطم","فلفل","بصل"],"time":1765190000,"worker":"Amira"}` | stores the 3 names in NVS (used in `load.name`); sets the system clock and the **RTC** if it differs by more than 5 s (`time` is UTC unix seconds); stores the worker name (NVS) and writes it in the CSV files. Sent at every connection and when the farmer changes her products. `worker` is optional. |
| `{"type":"ack","session":"0142-000012"}` | the session is published in the cloud: `sent=1` in `/sessions.csv`, removed from the RAM pending list. |
| `{"type":"resend","session":"0142-000012"}` | sends all `load` messages (and `finish` if closed) of that session again. |

### Reliability rules

- Every load and session is written to the SD card **before** it is sent.
- Duplicates are harmless: the app identifies a load by `(session, seq)` and the label by farmer + session.
- Session ids: `<cart number>-<counter>`, e.g. `0142-000012`; the counter is in NVS and never reused.
- Without a phone, closed sessions stay `sent=0` and are sent at the next connection. After a restart they are rebuilt from `/harvest.csv` + `/sessions.csv` (needs the SD card).
- Open session loads are also replayed at each connection so a phone that reconnects mid-harvest has them all.

### Mapping to the brief's proposal

| Brief | Implemented |
|---|---|
| `hello` with `device`, `fw` | `hello` with `cart`, `fw`, `pending` |
| `item` (veg, grams) when a vegetable is saved | `load` (`product`, `name`, `kg`) |
| `session` (items, total) when the harvest is closed | `finish` (`loads`); the phone sums the loads, it never invents weights |
| `worker` | field `worker` of `config` |
| `time` (ISO) | field `time` of `config` (unix UTC seconds) |
| `ack` (session int) | `ack` (session string) |
| device name `NESMA-CART` | `NESMA-CART-0142` (the app scans the prefix `NESMA-CART-`) |

## 3. IR tag (information only)

Arduino Uno + IR LED on D11: 38 kHz carrier in frames of **8 bursts of 600 µs ON / 600 µs OFF, then a 20 ms pause**. It carries no data: "tag here".
Each TSOP output goes LOW during a burst. ESP32 #2 counts falling edges per receiver in 100 ms windows (edges closer than 400 µs are noise):

- **seen**: ≥ 4 edges (`IR_MIN_EDGES`) on any receiver; a good signal gives 20-40.
- **steering**: centre strongest = straight; otherwise error = (R − L) / (L + C + R), proportional.
- **lost**: no good window for 1 s (`TAG_LOST_MS`) → `SEARCH`.

## 4. Files written on the SD card (ESP32 #1)

`/harvest.csv` : one row per vegetable saved at FINISH (first press)
```
time,session,worker,item,grams,source
2026-12-10 09:31:05,0142-000012,Amira,Tomato,1700,MEASURED
```
`/sessions.csv` : one row when the harvest is closed (second FINISH)
```
time,session,worker,tomato_g,pepper_g,onion_g,total_g,sent
2026-12-10 09:40:12,0142-000012,Amira,1700,800,0,2500,0
```
`time` is local time from the DS1307 (or `no-RTC`). `source` is `MEASURED`, or `SIMULATED` in demo builds. `sent` becomes `1` when the phone acknowledges the session.
