// =====================================================================
// NESMA cart - ESP32 #1
//   weighing (HX711) + 5 buttons + LCD 16x2 + RTC DS1307 + micro SD
//   + Bluetooth to the phone app + motor driver (commands from ESP32 #2)
//
// Tabs of this sketch:
//   config.h     every tunable value and the pin map
//   types.h      small shared structures
//   scale.ino    HX711, filter, calibration, zero, serial commands
//   harvest.ino  buttons, vegetable banking, FINISH logic, sessions
//   display.ino  LCD helpers and screens
//   storage.ino  RTC time, SD card CSV files, restore after a restart
//   ble.ino      Bluetooth (NimBLE) link to the app
//   motor.ino    drive commands from ESP32 #2 + L298N
//
// All global variables are declared here so every tab can see them.
// =====================================================================
#include <Arduino.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <RTClib.h>
#include <SPI.h>
#include <SD.h>
#include <HX711.h>
#include <Preferences.h>
#include <sys/time.h>
#include "config.h"
#include "types.h"
#if ENABLE_BLE
  #include <NimBLEDevice.h>
  #include <ArduinoJson.h>
  #include <deque>
#endif

// ---------------- hardware objects ----------------
LiquidCrystal_I2C lcd(LCD_ADDR, 16, 2);
RTC_DS1307 rtc;
SPIClass spiSD(VSPI);
HX711 scale;
Preferences prefs;              // namespace "nesma": session counter, worker, products

// ---------------- device status ----------------
bool     rtcOk = false, rtcRunning = false;
bool     sdOk = false, sdEverOk = false;
uint32_t sdRetryAt = 0;

// ---------------- scale ----------------
long     sampleBuf[SCALE_WIN];
int      bufIdx = 0, filled = 0;
CalPt    pts[3];
int      nPts = 0;
int      sgn = 1;                      // +1 / -1 depending on the load cell wiring
long     zeroOffset = 0;               // raw counts of the empty scale (saved in NVS "scale2")
uint32_t lastOk = 0, hxRestartAt = 0;
bool     hxEverOk = false;
float    wd = 0;                       // settled total weight on the cart (g)
float    startW = 0;                   // total weight when the current counting started
float    lastTotal = 0, lastSpread = 0;
bool     windowStable = false;
uint32_t unstableSince = 0, lastForce = 0;
uint8_t  colKind = COL_NONE;           // running zero / calibration measurement
int      colGot = 0, colTarget = 0;
int64_t  colSum = 0;
uint32_t colStart = 0;
float    colMass = 0;
// demo mode (DEMO_SIMULATED_WEIGHT): presence detection + generated weight
float    simBase = 0;                  // raw counts that mean "nothing new on the cart"
int      simDir = 0;                   // load cell direction, learned at the first item (0 = not yet)
bool     zeroReady = false;
bool     simCapture = false;           // take the next settled reading as simBase
bool     simLoaded = false;            // an item is being weighed
uint32_t simSince = 0, simStepAt = 0;
float    simPrevTarget = 0;
float    simItemD = 0;                 // counts of the item(s) being weighed
float    simGoal = 0;                  // weight (g) the display is heading to
float    simDelta = 0;                 // change from simBase (counts)

// ---------------- harvest ----------------
int      vegIdx = -1;                  // -1 = "Select Veg:"
uint32_t bankG[3] = {0, 0, 0};         // banked weight not saved yet
uint32_t sessG[3] = {0, 0, 0};         // weight saved in this session
int      sessLoads = 0;                // loads saved in this session (= last seq)
uint32_t sessionNum = 1;               // counter in NVS, never reused
char     sessionId[24] = "";
char     workerName[32] = "-";         // sent by the app, written in the CSV
SessionRec openSess;                   // loads of the open session (for resend)
SessionRec pend[MAX_PENDING];          // closed sessions not acknowledged yet
uint8_t  job = JOB_NONE;
int      jobArg = 0;
uint32_t jobStart = 0;

// buttons
bool     btnRaw[N_BUTTONS], btnStable[N_BUTTONS];
uint32_t btnChange[N_BUTTONS];

// ---------------- LCD ----------------
char     lcdShown[2][17] = {"", ""};
char     msg0[17] = "", msg1[17] = "";
bool     msgActive = false, msgFinal = false;
uint32_t msgUntil = 0;
uint32_t finalG[4] = {0, 0, 0, 0};     // end of harvest: Tomato, Pepper, Onion, total
int      finalNext = -1;               // next final screen (-1 = none)
bool     ackWaiting = false;           // show "Label published" after the final screens
uint32_t lastLcd = 0, lastDebug = 0;

// ---------------- Bluetooth ----------------
#if ENABLE_BLE
NimBLECharacteristic* txChar = nullptr;
volatile bool bleSubscribed = false;   // the phone listens to notifications
volatile bool bleHelloPending = false; // send hello + replay from loop()
volatile uint16_t bleMtu = 23;
struct RxMsg { char data[400]; };
QueueHandle_t bleRxQueue = nullptr;    // writes from the phone (BLE task -> loop)
std::deque<String> bleQueue;           // messages waiting to be notified
String   bleCur;                       // message being sent in chunks
size_t   bleCurOff = 0;
uint32_t bleLastSend = 0, bleLastWeight = 0;
#endif

// ---------------- motors ----------------
int      driveTargetL = 0, driveTargetR = 0;   // last valid command (-255..255)
int      driveCurL = 0, driveCurR = 0;         // after the ramp
uint32_t driveLastCmd = 0, driveLastStep = 0;
bool     driveFailsafe = true;
char     uartBuf[48];
int      uartLen = 0;
char     serBuf[64];
int      serLen = 0;

// =====================================================================
void setup() {
  Serial.begin(115200);
  delay(100);   // only here, once: let the USB serial come up
  Serial.println();
  Serial.println("=== NESMA cart - ESP32 #1 (firmware " FW_VERSION ") ===");
#if DEMO_SIMULATED_WEIGHT
  Serial.println("*** DEMO: the weight numbers are SIMULATED (the load cell only detects an item) ***");
#endif

  // 1. buttons
  for (int i = 0; i < N_BUTTONS; i++) {
    pinMode(BTN_PINS[i], INPUT_PULLUP);
    btnRaw[i] = btnStable[i] = false;
    btnChange[i] = 0;
  }

  // 2. I2C + LCD (the library may reset the I2C pins: set them again)
  Wire.begin(PIN_SDA, PIN_SCL);
  lcd.init();
  lcd.backlight();
  Wire.begin(PIN_SDA, PIN_SCL);
  Wire.setClock(100000);
  lcdLine(0, "NESMA cart");
  lcdLine(1, "Starting...");

  // 3. RTC
  rtcBegin();
  Wire.begin(PIN_SDA, PIN_SCL);

  // 4. SD card
  sdBegin();

  // 5. HX711 + stored calibration + session counter
  prefs.begin("nesma", false);
  scaleBegin();
  harvestBegin();       // session id, worker name
  restoreFromSd();      // open + pending sessions after a restart

  // 6. Bluetooth
  bleBegin();

  // 7. motors + UART from ESP32 #2
  motorBegin();

  Serial.println("Ready. Serial commands: t | c<grams> | p | r | M,<left>,<right> | h");
}

void loop() {
  driveLoop();      // UART drive commands, fail-safe, motor ramp
  scaleLoop();      // HX711 samples / simulation
  checkButtons();   // debounced, one action per press
  jobLoop();        // actions waiting for a stable weight
  serialLoop();     // USB serial commands
  bleLoop();        // Bluetooth send queue + messages from the phone
  storageLoop();    // SD card retry after an error

  uint32_t now = millis();
  if (now - lastLcd >= LCD_REFRESH_MS) {
    lastLcd = now;
    drawScreen();
  }
  if (NESMA_DEBUG && now - lastDebug >= 1000) {
    lastDebug = now;
    debugLine();
  }
  delay(1);   // 1 ms: yield to the BLE / system tasks
}
