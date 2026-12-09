#pragma once
// =====================================================================
// NESMA cart - ESP32 #2 : perception + following decision.
// Reads the IR tag (3 receivers), 2 side ultrasonic sensors and the
// front VL53L0X, decides, and sends "M,<left>,<right>*<CS>" to ESP32 #1.
//
// EVERY tunable value of this sketch is in this file.
// =====================================================================
#include <stdint.h>

// ---------------------------------------------------------------------
// Feature flags
// ---------------------------------------------------------------------
#define NESMA_DEBUG        1   // 1 = a status line every DEBUG_PERIOD_MS
#define USE_VL53L0X         0   // 0 = no front sensor (bench test of the IR only): the front is treated as clear
#define USE_SIDE_SONARS     1   // 0 = ignore the two HC-SR04 (they are "clear")
#define RGB_ACTIVE_HIGH     1   // HW-479: 1 = a HIGH pin lights the colour (common cathode); 0 = common anode
#define PROPORTIONAL_STEER  1   // 1 = proportional steering, 0 = fixed turn left / right
#define STEER_INVERT        0   // 1 = swap the turn direction (if the cart turns away from the tag)

// ---------------------------------------------------------------------
// Pins (ESP32 #2) - do not change unless the wiring changes
// ---------------------------------------------------------------------
constexpr int PIN_SONAR_L_TRIG = 22, PIN_SONAR_L_ECHO = 23;   // ECHO is 5 V: divider 1k + 2k!
constexpr int PIN_SONAR_R_TRIG = 18, PIN_SONAR_R_ECHO = 19;
constexpr int PIN_SDA = 21, PIN_SCL = 4;                      // VL53L0X
constexpr int PIN_IR_L = 34, PIN_IR_C = 35, PIN_IR_R = 36;    // TSOP outputs, active LOW, input only
constexpr int PIN_LED_STOP = 26;                              // red: stopped because of an obstacle
constexpr int PIN_RGB_R = 25, PIN_RGB_G = 27, PIN_RGB_B = 5;
constexpr int PIN_UART_TX = 17;                               // -> GPIO 34 of ESP32 #1

// ---------------------------------------------------------------------
// Distances (cm)
// ---------------------------------------------------------------------
constexpr int FRONT_STOP_CM          = 40;   // worker closer than this: HOLD (stop)
constexpr int FRONT_GO_CM            = 50;   // move again above this
constexpr int FRONT_EMERGENCY_CM     = 15;   // anything this close in front: OBSTACLE stop
constexpr int FRONT_EMERGENCY_GO_CM  = 22;   // resume above this
constexpr int SIDE_STOP_CM           = 30;   // side obstacle closer than this: OBSTACLE stop
constexpr int SIDE_GO_CM             = 45;   // resume above this
constexpr int SLOW_ZONE_CM           = 110;  // slow down gradually between FRONT_GO_CM and this
constexpr int NO_ECHO_CM             = 999;  // "no echo / out of range" = clear

// ---------------------------------------------------------------------
// IR tag detection
// ---------------------------------------------------------------------
constexpr int      IR_MIN_EDGES      = 4;      // falling edges in one window = "tag seen" (good signal: 20-40)
constexpr uint32_t IR_WINDOW_MS      = 100;
constexpr uint32_t IR_GLITCH_US      = 400;    // edges closer than this are noise (the tag pulses are 1200 us apart)
constexpr uint32_t IR_SEEN_HOLD_MS   = 700;    // the tag counts as "seen" this long after the last good window
constexpr uint32_t TAG_LOST_MS       = 1000;   // no IR for this long: stop and go back to SEARCH

// ---------------------------------------------------------------------
// Speeds: commands are -255..255. ESP32 #1 adds a minimum PWM and a ramp.
// ---------------------------------------------------------------------
constexpr int   SPEED_BASE           = 150;    // straight, worker far away
constexpr int   SPEED_NEAR           = 90;     // when close to FRONT_GO_CM
constexpr int   SPEED_TURN_MAX       = 110;    // largest difference added / removed on a wheel
constexpr int   SPEED_MIN_CMD        = 70;     // never send a non-zero speed below this
constexpr int   SPEED_MAX            = 220;
constexpr float STEER_GAIN           = 1.4f;   // err (-1..1) * gain * SPEED_TURN_MAX
constexpr float STEER_DEADBAND       = 0.12f;  // |err| below this = straight
constexpr int   DROPOUT_SPEED_PCT    = 60;     // % of the speed while the signal is weak (tag briefly lost)

// ---------------------------------------------------------------------
// Timing
// ---------------------------------------------------------------------
constexpr uint32_t CMD_PERIOD_MS     = 50;     // "M,l,r" is sent every 50 ms, also when stopped
constexpr uint32_t DEBUG_PERIOD_MS   = 200;
constexpr uint32_t LOOP_PERIOD_MS    = 20;     // decision rate
constexpr uint32_t SONAR_GAP_MS      = 40;     // between two HC-SR04 triggers (left, then right)
constexpr uint32_t SONAR_TIMEOUT_US  = 30000;  // no echo after 30 ms = no echo
constexpr uint32_t VL53_PERIOD_MS    = 50;     // continuous ranging period
constexpr uint32_t FRONT_TIMEOUT_MS  = 400;    // VL53L0X silent this long = sensor error = stop
constexpr uint32_t VL53_I2C_HZ       = 20000;  // measured on our wiring: 20 kHz = 200/200 good, 100 kHz loses messages
constexpr uint32_t FRONT_RETRY_MS    = 2000;   // while stopped in ERROR: try to start the VL53L0X again this often
