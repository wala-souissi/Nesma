# NESMA cart ↔ app Bluetooth protocol (v1)

This is the contract between the ESP32 firmware and the NESMA app. The app's
virtual test cart (`lib/services/cart/mock_cart.dart`) follows it exactly, so
anything that works with the test cart works with a firmware that follows
this document.

## 1. Bluetooth (BLE GATT)

All values are in `lib/services/cart/cart_ble_config.dart`. Change them there
if the firmware uses others.

| Item | Value |
|------|-------|
| Advertised name | the cart ID, e.g. `NESMA-CART-0142` |
| Service UUID | `4e45534d-4100-4000-8000-000000000001` |
| TX characteristic (cart → phone) | `4e45534d-4100-4000-8000-000000000002`, **NOTIFY** |
| RX characteristic (phone → cart) | `4e45534d-4100-4000-8000-000000000003`, **WRITE** |
| MTU requested by the phone | 247 |

- One message = one JSON object = one notification (or one write), UTF-8.
- Keep each message under 240 bytes (Arabic letters take 2 bytes each).
  A longer message split over several notifications is still accepted by
  the app (it joins chunks until the JSON is complete), but avoid it.
- The app finds the cart **by its advertised name** (`NESMA-CART-…`), so the
  name must be in the advertising packet or the scan response.
- **Connection sequence (app side):** connect → MTU 247 (Android) → discover
  services → enable notifications on TX. The firmware must wait for this
  last step (the TX CCCD being written, `onSubscribe` in NimBLE) before
  sending `hello` and replaying its SD card. Anything notified earlier is
  lost.
- Then the phone writes `config` on RX.
- Phone writes use "write with response". A `config` longer than the MTU
  uses a BLE long write, so the RX characteristic must accept it (NimBLE
  does by default).

## 2. How a harvest works on the cart

1. The farmer presses **product button 1, 2 or 3**. This opens a *load* for
   that product. The cart remembers the scale weight at that moment.
2. She puts the produce in the cart.
3. Pressing **another product button**, **TARE**, or **FINISH** closes the
   load. Its weight = scale now − scale when the load was opened. A load under
   0.05 kg is ignored.
4. **FINISH** closes the session. One session = one label in the catalogue.
5. The first product press after FINISH starts a **new session**.

## 3. Messages: cart → phone (TX, notify)

### hello

Sent once, right after the phone connects.

```json
{"type":"hello","cart":"NESMA-CART-0142","fw":"1.0","pending":2}
```

`pending` = finished sessions on the SD card not acknowledged yet. The app
refuses (and disconnects) a cart whose ID is not the farmer's cart.

### weight_update

Live scale reading, every ~250–500 ms while connected. **Display only, never
saved.**

```json
{"type":"weight_update","session":"0142-000123","product":0,"kg":4.215}
```

`session` and `product` are omitted when no session or product is active.

### load

A closed load. It is saved as one record in the farmer's harvest history.

```json
{"type":"load","session":"0142-000123","seq":1,"product":0,"name":"طماطم","kg":4.2,"ts":1765190000}
```

| Field | Rule |
|-------|------|
| `session` | `[A-Za-z0-9_-]`, 1–64 chars, **never reused by this cart** (e.g. cart number + counter stored in NVS) |
| `seq` | 1, 2, 3 … inside the session, shared by loads and finish |
| `product` | button index 0, 1 or 2 |
| `name` | product name received in the last `config` (recommended). If missing, the app uses the farmer's current product for that button. |
| `kg` | > 0 and < 1000 |
| `ts` | RTC Unix time in seconds. Omit it, or send a value before 2024, if the RTC is not set: the app then uses the reception time. |

### finish

```json
{"type":"finish","session":"0142-000123","seq":4,"loads":3,"ts":1765190600}
```

`loads` = number of `load` messages in this session. The app publishes only
when it has received all of them, otherwise it sends `resend`.

## 4. Messages: phone → cart (RX, write)

| Message | Meaning | What the cart does |
|---------|---------|--------------------|
| `{"type":"config","products":["طماطم","فلفل","بصل"],"time":1765190000,"worker":"Amira Ben Salah"}` | The farmer's three products, in button order, the current time (Unix seconds, server-corrected) and, optionally, her name (`worker`, written in the SD card records). Sent at each connection and when she changes her season products. | Store the products in NVS and use them for `name`. Set the ESP32 clock from `time` (`settimeofday`) so `ts` is right even without an RTC module, as long as the cart stays powered. |
| `{"type":"ack","session":"0142-000123"}` | The session is **safely published in the cloud**. | Delete it from the SD card. |
| `{"type":"resend","session":"0142-000123"}` | Some loads are missing. | Send all of this session's `load` messages and its `finish` again. |

## 5. Offline work and safety rules for the firmware

- **Write every `load` and `finish` to the SD card before sending it.** Keep
  each session there until its `ack` arrives.
- **After every connection**, send `hello`, then replay all unacknowledged
  sessions in order (their loads, then their finish). This covers harvests
  made out of range and lost notifications.
- **Repeated FINISH:** pressing FINISH again, with no open session, may send
  the same `finish` again. The app publishes a session **only once** and
  answers with a new `ack`.
- **Duplicates are harmless:** the app identifies a load by
  `(session, seq)` and the label by `farmerId_session`.
- **The phone decides the publication time:** the server timestamp is used,
  and the label expires exactly 7 days later. The cart time is only the
  harvest time.

## 6. What the app does with it

```text
load/finish → dedupe (session, seq) → all loads present?
            → saved on the phone (survives app restart)
            → Firestore: harvests (one per load) + ONE label per session
            → ack → cart clears its SD card
no network  → stays on the phone, retried automatically (15 s … 5 min)
```

## 7. Firmware

The firmware is in `TSYP 14/code/` (outside this app folder): `esp32_1_cart/`
(weighing, SD, LCD, RTC, Bluetooth, motors), `esp32_2_follow/` (following and
obstacles), `PROTOCOL.md` (UART + this Bluetooth protocol as implemented) and
`README.md` (libraries, upload, tests). It implements this document with the
cart's buttons: FINISH (first press) sends one `load` per saved vegetable,
FINISH (second press) sends `finish`. The older single-board `code.ino` is
replaced by it.
