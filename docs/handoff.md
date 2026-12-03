# Nesma: project handoff for Claude Code

Summary of the whole conversation up to 3 Dec 2026, so work can continue in a new session. Sections marked **(proposed)** are design proposals to confirm with the user, not decisions already made.

## 1. Project

**Nesma** is a low-cost, person-following harvest cart with integrated weighing, a mobile app and a digital harvest label. It is designed for women agricultural workers in Tunisia.

- Competition: TSYP14 Women and Rural Agriculture Innovation Challenge (IEEE). The Phase 1 report deadline was 5 Nov 2026.
- Language: the user writes in English and sometimes French or Tunisian Arabic. Replies are in English unless asked otherwise.
- The business model targets mainly women farmers, and may include group farms. There is no market-size estimate in the report.

## 2. What the cart is supposed to do

### 2.1 Goals
1. **Carry the harvest** so the worker does not carry heavy crates by hand.
2. **Follow the worker** along the rows, without remote control and without her touching it.
3. **Weigh each load** on the cart, so the weight is measured at the field and not guessed later.
4. **Record what was harvested** (vegetable, weight, time) even where there is no internet.
5. **Produce a digital harvest label** at the end of each harvest, and sync the records to a mobile app when a connection is available.

### 2.2 The two controllers

| Board | Job | Main parts |
|-------|-----|------------|
| **ESP32 #1** (motion and safety) | Follow the worker, avoid obstacles, stop safely | IR tag + 3 TSOP1838 receivers, HC-SR04 ultrasonic, motor drivers, E-stop |
| **ESP32 #2** (weighing, UI, data) | Weigh, show information, take button input, store and send records | HX711 + 5 kg load cell, LCD 1602 I2C, 5 buttons, microSD, RTC, Wi-Fi |

The two boards are kept separate so a problem in the weighing, display or Wi-Fi code can never affect the motion and safety code.

### 2.3 Person following (ESP32 #1)
- The worker wears a small **coded IR tag**. The cart has **three TSOP1838 IR receivers** (left, centre, right).
- The cart compares the signal on the three receivers to know whether the worker is to the left, ahead or to the right, and steers to keep her centred.
- The ultrasonic sensor (HC-SR04) measures distance. A **dead band of 60/40 cm** is used: the cart stops when closer than 40 cm and moves when farther than 60 cm, so it does not jitter back and forth.
- **Tag-loss timeout:** if the tag signal is lost for a set time, the cart stops.
- **Latching E-stop:** pressing the emergency stop cuts the motors and stays stopped until deliberately reset.
- IR only: **no UWB and no computer vision**.

### 2.4 Weighing and harvest workflow (ESP32 #2)

**Normal flow of one harvest session (proposed from the report; refine with the user):**

1. **Power on.** The plate must be empty. The scale tares itself. The LCD shows "Select veg".
2. **Select the vegetable** with one of the 3 buttons (Tomato, Pepper, Onion). The LCD shows the vegetable name on row 1 and the live weight on row 2.
3. **Harvest.** The worker puts the crop on the cart while it follows her. The weight updates (averaged, so the digits are steady).
4. **One record per load.** When a load is finished (or she changes vegetable), the weight is saved as one record: vegetable, net weight, date and time.
5. **TARE button** is used to zero the scale (for example after placing an empty crate).
6. **FINISH button** closes the harvest. The LCD shows "Harvest completed", and the **digital harvest label** is generated with the totals for the session.
7. **Sync.** When Wi-Fi is available, the stored records are sent to the app.

State machine **(proposed)**:

| State | Meaning | Goes to |
|-------|---------|---------|
| IDLE | Waiting, no vegetable chosen | SELECTED (vegetable button) |
| SELECTED | Vegetable chosen, weighing live | SELECTED with another vegetable (record the load first), or FINISHED (FINISH button) |
| FINISHED | Session closed, label generated | IDLE or SELECTED (vegetable button starts a new session) |

### 2.5 Digital harvest label
Generated when FINISH is pressed. It is the proof of what was harvested.

**Proposed contents:**
- Harvest/session ID
- Worker or group ID (set in the app)
- Date and time (start and end)
- List of records: vegetable and weight of each load
- Total weight per vegetable and overall total
- Cart ID

It is meant to be shown in the app (and later shared, for example with a cooperative or buyer), replacing handwritten notes.

## 3. Connection to the mobile app (to be developed later)

### 3.1 Principle
The cart works **fully offline**. It never needs the app or the internet to follow, weigh or record. The app is for viewing, managing and sharing the data.

### 3.2 Data path
1. The cart stores each record on the **microSD card** as soon as it is made (so nothing is lost if power is cut).
2. When the phone is on the same network (the cart's Wi-Fi, or a shared hotspot/field Wi-Fi), ESP32 #2 sends the stored records to the app as **JSON** over Wi-Fi.
3. The app confirms receipt. The cart then marks those records as "synced" (it keeps them until confirmed, so none are lost).
4. The app builds the harvest history and displays the digital harvest label.

### 3.3 Proposed record format (JSON, to confirm)
```json
{
  "cart_id": "NESMA-001",
  "session_id": "2026-12-03-001",
  "start": "2026-12-03T07:30:00",
  "end": "2026-12-03T11:05:00",
  "records": [
    { "veg": "Tomato", "weight_g": 12450, "time": "2026-12-03T08:10:12" },
    { "veg": "Pepper", "weight_g": 8300,  "time": "2026-12-03T09:02:40" }
  ],
  "totals": { "Tomato": 12450, "Pepper": 8300, "all": 20750 },
  "synced": false
}
```

### 3.4 What the app should do (proposed)
- Connect to the cart and download new sessions.
- Show the list of harvests, with totals per vegetable.
- Show and share the digital harvest label.
- Let the user name the worker or group and edit the vegetable list.
- Work without internet: it reads from the cart over local Wi-Fi.
- Per the report, the app does **not** include short lessons or training content.

### 3.5 Open questions for the app
- Android only or also iOS? Native, Flutter or a web app?
- Does the cart create its own Wi-Fi (access point) or join the phone's hotspot?
- Do records need cloud backup, or stay local to the phone?
- Where does the harvest label get shared (PDF, image, QR code)?

## 4. Deliverables already made (in `/home/claude`)

| File | Content |
|------|---------|
| `nesma_report_template.tex` + logo PNGs | Phase 1 report, 6 pages, in the SSCS/TSYP13 template style |
| `nesma_overleaf_project.zip`, `nesma_overleaf_project_sans.zip` | Overleaf projects (the sans-serif one is the final font choice) |
| `nesma_report_sans_preview.pdf` | Preview of the sans-serif report, with the Nesma emblem under the title |
| `nesma_parts_list_v2.tex/.pdf/.zip` | Parts list for 2S 18650, total about 325 to 532 TND |
| `loadcell_mounting.png` | Side view of the load cell mounting |
| `nesma_wiring_esp32_2.png` | Wiring diagram of ESP32 #2 (it also shows SD and buzzer, which are not wired yet) |
| `nesma_logo_*.png/.svg` | Logo concepts |
| `nesma_wiring_stage1.md` | Wiring of Stage 1 (see section 5) |

Known open issue in the report: citation `[?]` for `trace` (the bibitem is missing in the user's version).

Power (in the parts list): 2S 18650 (2 x 18650 + 2S holder + BMS, 8.4 V charger, fuse, switch, E-stop, LM2596 set to 5.0 V, divider 100k/47k for battery sense).

## 5. Current hardware state (Stage 1, ESP32 #2): working

LCD, HX711 detected and 5 buttons all work.

| Part | Connection |
|------|------------|
| LCD 1602 I2C (0x27) | VCC to VIN (5 V), GND, SDA to GPIO 21, SCL to GPIO 19 |
| HX711 | VCC to 3V3, GND, DT to GPIO 23, SCK to GPIO 22 |
| Load cell to HX711 | Red E+, Black E-, White A-, Green A+ (typical colours) |
| Buttons (other side to GND, `INPUT_PULLUP`) | GPIO 13 Tomato, 15 Pepper, 4 Onion, 2 FINISH, 12 TARE |

Notes:
- GPIO 2, 12 and 15 are boot-strapping pins. Do not hold those buttons during reset.
- GPIO 19 and 23 are also SPI pins. When the microSD module is added, its pins must be reassigned.
- The LCD only worked after moving SCL from GPIO 22 to 19 (22 is used by the HX711).
- Mounting: one end of the load cell is fixed to the base plate with a spacer. The other end is under the top plate with a spacer. Keep a 2 to 3 mm gap and use overload screws.

## 6. Current software state

The Stage 1 sketch (not included here, to keep this file short) does the following:
- Shows vegetable name and weight on the LCD.
- 10-sample moving average, 500 ms display refresh, 5 g hysteresis, values under 5 g shown as zero (steady digits).
- Calibration factor saved in the ESP32 memory (`Preferences`), restored at boot; the LCD shows "Calibrate me!" until calibrated.
- Debounced buttons: 3 vegetables, TARE, FINISH.
- FINISH shows "Harvest / completed" on the LCD and prints a line on the serial port. It does **not** yet close a session or save anything (the excerpt the user attached, "FINISH only shows the button's name", described an earlier test sketch).
- Serial commands (115200, "Nouvelle ligne"): `t` tare, `c500` calibrate with 500 g, `k500` ratio correction with 500 g, `d` debug (raw, grams, factor), `p` show factor, `r` reset factor.

## 7. Problem being solved when this handoff was written

The weight shown on the LCD is **wrong** (the fast-changing digits are fixed).

- The cause is not confirmed. The user's serial output so far showed only the "Ready" message, never a factor or a reading.
- The user thinks it is a ratio problem. Likely causes:
  - Calibration not done, or not saved.
  - The known mass typed in kg instead of grams (for example `c0.5`).
  - Tare done with the mass on the plate.
  - Mechanical: plates touching, overload screw pressing, wire tension.
- **Next step:** ask the user to send the output of `d` with a known mass and the real mass, then a second mass. Constant ratio: use `k`. Right with one mass and wrong with another: mechanical problem or non-linearity.

## 8. Remaining work (in order)

1. Confirm weighing accuracy (needs the user's `d` output and masses).
2. One-record-per-load logic: select vegetable, accumulate weight, save the record when the load ends, FINISH closes the session.
3. microSD logging (reassign pins because 19 and 23 are used) + DS3231 RTC for timestamps.
4. Wi-Fi JSON sync and generation of the digital harvest label.
5. ESP32 #1: person following (IR tag + 3 TSOP1838 + HC-SR04, dead band, tag-loss timeout, latching E-stop) and motor drivers.
6. Power: 2S 18650 + BMS + LM2596 (5.0 V), battery sense divider.
7. The mobile app (later), after the open questions in section 3.5 are answered.
8. The user's 4-day plan: wiring of all parts (given earlier in the conversation).

## 9. User preferences
- Explanations step by step, simple, and complete code when code is asked ("give the whole code", "don't forget the buttons").
- Diagrams and photos of the circuit are welcome.
- The user wants the LCD digits stable and readable.
