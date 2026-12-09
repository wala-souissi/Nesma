#pragma once
// =====================================================================
// NESMA cart - ESP32 #1 : weighing, harvest records, LCD, RTC, SD card,
// Bluetooth (phone app) and motor driver.
//
// EVERY tunable value of this sketch is in this file.
// =====================================================================
#include <stdint.h>

// ---------------------------------------------------------------------
// Feature flags
// ---------------------------------------------------------------------
#ifndef NESMA_DEBUG
#define NESMA_DEBUG           1   // 1 = print debug lines on the USB serial
#endif
#ifndef DEMO_SIMULATED_WEIGHT
#define DEMO_SIMULATED_WEIGHT  0   // 1 = SIMULATED weights (no load cell). CSV source = SIMULATED
#endif
#ifndef ENABLE_BLE
#define ENABLE_BLE             1   // 0 = build without Bluetooth
#endif
#ifndef ENABLE_MOTORS
#define ENABLE_MOTORS          1   // 0 = build without the motor driver
#endif
#ifndef BENCH_SERIAL_MOTOR
#define BENCH_SERIAL_MOTOR     1   // 1 = also accept "M,<left>,<right>" typed on the USB serial
#endif
#ifndef IDLE_TARE_REZERO
#define IDLE_TARE_REZERO       1   // 1 = TARE with no vegetable selected re-zeros the EMPTY scale
#endif
#ifndef LCD_SHOW_BLE_MARK
#define LCD_SHOW_BLE_MARK      1   // 1 = a '*' at the end of line 1 when the phone is connected
#endif

#define DBG(...) do { if (NESMA_DEBUG) Serial.printf(__VA_ARGS__); } while (0)

// ---------------------------------------------------------------------
// Identity. CART_ID is the name the phone scans for. It MUST be the cart
// ID registered for the farmer in the app (prefix "NESMA-CART-").
// ---------------------------------------------------------------------
#define CART_ID      "NESMA-CART-0142"
#define CART_NUMBER  "0142"          // used inside session ids: 0142-000012
#define FW_VERSION   "1.0"

// ---------------------------------------------------------------------
// Pins (ESP32 #1) - do not change unless the wiring changes
// ---------------------------------------------------------------------
constexpr int     PIN_SDA = 21, PIN_SCL = 19;        // LCD + RTC (I2C)
constexpr uint8_t LCD_ADDR = 0x27;                   // try 0x3F if the LCD stays blank
constexpr int     PIN_HX_DT = 23, PIN_HX_SCK = 22;   // HX711

constexpr int N_BUTTONS = 5;
constexpr int BTN_PINS[N_BUTTONS] = {13, 15, 4, 5, 12};   // to GND, INPUT_PULLUP
enum { B_TOMATO = 0, B_PEPPER = 1, B_ONION = 2, B_FINISH = 3, B_TARE = 4 };
static const char* const VEG_NAME[3] = {"Tomato", "Pepper", "Onion"};

constexpr int PIN_SD_SCK = 18, PIN_SD_MOSI = 17, PIN_SD_MISO = 35, PIN_SD_CS = 16;

constexpr int PIN_ENA = 25, PIN_IN1 = 26, PIN_IN2 = 27;   // left motor
constexpr int PIN_ENB = 33, PIN_IN3 = 32, PIN_IN4 = 14;   // right motor
constexpr int PIN_UART_RX = 34;                           // from ESP32 #2 TX (GPIO 17)

// ---------------------------------------------------------------------
// Weighing (see weighing_unit_v2.ino)
// ---------------------------------------------------------------------
constexpr int   SCALE_WIN       = 12;      // samples in the filter window (HX711 gives ~10/s)
constexpr int   SCALE_TRIM      = 3;       // drop the 3 lowest and 3 highest samples
constexpr float STABLE_G        = 3.0f;    // "settled" when the window varies less than this (raise to 6 if it never settles)
constexpr float SNAP_G          = 2.0f;    // the displayed weight changes only by at least this
constexpr float DEAD_G          = 1.5f;    // below this the weight reads 0
constexpr uint32_t UNSTABLE_FORCE_MS = 3000;   // never settles: show the value anyway after this
constexpr uint32_t STABLE_WAIT_MS    = 1500;   // max wait for a stable value on TARE / FINISH / vegetable change
constexpr uint32_t HX_STALL_MS       = 1500;   // HX711 silent for this long: power-cycle it
constexpr int   ZERO_SAMPLES    = 25;      // fresh samples averaged for a zero (empty scale)
constexpr int   CAL_SAMPLES     = 30;      // fresh samples averaged for a calibration point
constexpr uint32_t COLLECT_TIMEOUT_MS = 6000;

// ---------------------------------------------------------------------
// Harvest / display
// ---------------------------------------------------------------------
constexpr uint32_t DEBOUNCE_MS      = 40;
constexpr uint32_t LCD_REFRESH_MS   = 250;     // 4 Hz max
constexpr uint32_t SAVED_MSG_MS     = 1500;    // "Saved Tomato" after the first FINISH (0 = off)
constexpr uint32_t HARVEST_MSG_MS   = 4000;    // "Harvest sent" + total after the second FINISH
constexpr uint32_t SHORT_MSG_MS     = 1500;

constexpr int MAX_LOADS   = 24;                // loads kept in RAM per session (all of them are on the SD card)
constexpr int MAX_PENDING = 4;                 // closed sessions kept in RAM until the phone acknowledges them

// ---------------------------------------------------------------------
// Time. The DS1307 holds LOCAL time. The phone sends UTC unix time.
// ---------------------------------------------------------------------
constexpr int32_t  TZ_OFFSET_SEC     = 3600;        // Tunisia: UTC+1 (no daylight saving)
constexpr uint32_t MIN_VALID_UNIX    = 1704067200;  // 2024-01-01: earlier = clock not set
constexpr int32_t  RTC_SYNC_LIMIT_S  = 5;           // phone time replaces the RTC if it differs more than this

// ---------------------------------------------------------------------
// SD card files (FAT32)
// ---------------------------------------------------------------------
constexpr uint32_t SD_FREQ_HZ = 4000000;
#define HARVEST_CSV   "/harvest.csv"
#define SESSIONS_CSV  "/sessions.csv"
#define SESSIONS_TMP  "/sessions.tmp"
constexpr uint32_t RESTORE_TAIL_BYTES = 65536;      // at start-up only the end of each CSV is scanned

// ---------------------------------------------------------------------
// Bluetooth (BLE) - must match lib/services/cart/cart_ble_config.dart
// ---------------------------------------------------------------------
#define BLE_SERVICE_UUID "4e45534d-4100-4000-8000-000000000001"
#define BLE_TX_UUID      "4e45534d-4100-4000-8000-000000000002"   // cart -> phone, NOTIFY
#define BLE_RX_UUID      "4e45534d-4100-4000-8000-000000000003"   // phone -> cart, WRITE
constexpr uint16_t BLE_MTU            = 247;
constexpr uint32_t BLE_NOTIFY_GAP_MS  = 15;     // pause between two notifications
constexpr uint32_t BLE_WEIGHT_MS      = 500;    // live weight to the phone
constexpr size_t   BLE_QUEUE_MAX      = 48;     // messages waiting to be sent

// ---------------------------------------------------------------------
// Motors (L298N). Commands come from ESP32 #2 as "M,<left>,<right>*<cs>".
// ---------------------------------------------------------------------
#define INVERT_LEFT   0        // 1 = left motor wires are swapped
#define INVERT_RIGHT  0
#define SWAP_SIDES    0        // 1 = the "left" command drives the right motor and vice versa
constexpr uint32_t MOTOR_PWM_HZ      = 2000;
constexpr int      MOTOR_MIN_DUTY    = 90;     // 0..255, lowest duty that really turns the wheels (tune it)
constexpr int      MOTOR_DEADBAND    = 8;      // |command| below this = stop
constexpr int      MOTOR_RAMP_UP     = 12;     // command units added per MOTOR_STEP_MS when speeding up
constexpr int      MOTOR_RAMP_DOWN   = 40;     // ... when slowing down (a stop is always immediate)
constexpr uint32_t MOTOR_STEP_MS     = 10;
constexpr uint32_t DRIVE_TIMEOUT_MS  = 300;    // no valid command for this long = motors stop (fail-safe)
constexpr bool     DRIVE_REQUIRE_CHECKSUM = true;   // UART lines from ESP32 #2 must carry *CS
