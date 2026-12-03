// Nesma - ESP32 #2 (weighing, UI, data). Single source of truth for pins.
// Source: docs/handoff.md section 5 (Stage 1, verified working).
#pragma once

// LCD 1602 I2C (address 0x27)
#define PIN_LCD_SDA   21
#define PIN_LCD_SCL   19   // moved from 22: GPIO 22 is used by the HX711
#define LCD_ADDR      0x27

// HX711 + 5 kg load cell
#define PIN_HX711_DT  23
#define PIN_HX711_SCK 22

// Buttons: other side to GND, INPUT_PULLUP
// GPIO 2, 12, 15 are boot-strapping pins: never hold them during reset.
#define PIN_BTN_TOMATO 13
#define PIN_BTN_PEPPER 15
#define PIN_BTN_ONION   4
#define PIN_BTN_FINISH  2
#define PIN_BTN_TARE   12

// TODO (not wired yet): microSD, DS3231 RTC, buzzer.
// GPIO 19 and 23 are SPI pins, so the microSD module needs different pins
// than the default VSPI. Reassign here when the SD module is added.
