#pragma once

#include <stdint.h>

#define NESMA_DEBUG        1
#define FIXED_PATH          1
#define USE_VL53L0X         0
#define USE_SIDE_SONARS     1
#define RGB_ACTIVE_HIGH     1
#define PROPORTIONAL_STEER  1
#define STEER_INVERT        0

constexpr int PIN_SONAR_L_TRIG = 22, PIN_SONAR_L_ECHO = 23;
constexpr int PIN_SONAR_R_TRIG = 18, PIN_SONAR_R_ECHO = 19;
constexpr int PIN_SDA = 21, PIN_SCL = 4;
constexpr int PIN_IR_L = 34, PIN_IR_C = 35, PIN_IR_R = 36;
constexpr int PIN_LED_STOP = 26;
constexpr int PIN_RGB_R = 25, PIN_RGB_G = 27, PIN_RGB_B = 5;
constexpr int PIN_START = 0;
constexpr int PIN_UART_TX = 17;

constexpr int FRONT_STOP_CM          = 40;
constexpr int FRONT_GO_CM            = 50;
constexpr int FRONT_EMERGENCY_CM     = 15;
constexpr int FRONT_EMERGENCY_GO_CM  = 22;
constexpr int SIDE_STOP_CM           = FIXED_PATH ? 45 : 30;
constexpr int SIDE_GO_CM             = FIXED_PATH ? 55 : 45;
constexpr int SLOW_ZONE_CM           = 110;
constexpr int NO_ECHO_CM             = 999;

constexpr int      IR_MIN_EDGES      = 4;
constexpr uint32_t IR_WINDOW_MS      = 100;
constexpr uint32_t IR_GLITCH_US      = 400;
constexpr uint32_t IR_SEEN_HOLD_MS   = 700;
constexpr uint32_t TAG_LOST_MS       = 1000;

constexpr int   SPEED_BASE           = 150;
constexpr int   SPEED_NEAR           = 90;
constexpr int   SPEED_TURN_MAX       = 110;
constexpr int   SPEED_MIN_CMD        = 70;
constexpr int   SPEED_MAX            = 220;
constexpr float STEER_GAIN           = 1.4f;
constexpr float STEER_DEADBAND       = 0.12f;
constexpr int   DROPOUT_SPEED_PCT    = 60;

constexpr uint32_t CMD_PERIOD_MS     = 50;
constexpr uint32_t DEBUG_PERIOD_MS   = 200;
constexpr uint32_t LOOP_PERIOD_MS    = 20;
constexpr uint32_t SONAR_GAP_MS      = 40;
constexpr uint32_t SONAR_TIMEOUT_US  = 30000;
constexpr uint32_t VL53_PERIOD_MS    = 50;
constexpr uint32_t FRONT_TIMEOUT_MS  = 400;
constexpr uint32_t VL53_I2C_HZ       = 20000;
constexpr uint32_t FRONT_RETRY_MS    = 2000;

struct PathStep { int percent; int turn; };
constexpr PathStep PATH[] = {
  {30,   0},
  {12, -18},
  {14,   0},
  {12,  18},
  {32,   0},
};
constexpr int      PATH_STEPS     = sizeof(PATH) / sizeof(PATH[0]);
constexpr int      PATH_SPEED     = 130;
constexpr int      PATH_TRIM      = 0;
constexpr uint32_t PATH_TIME_MS   = 3500;
constexpr uint32_t AUTO_START_MS  = 8000;
constexpr uint32_t BUTTON_WAIT_MS = 3000;
