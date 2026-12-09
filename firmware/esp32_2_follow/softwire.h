#pragma once
// =====================================================================
// Software I2C (master) for the VL53L0X.
// Why: when the sensor link has errors, the ESP32 core's own I2C driver can
// crash ("Guru Meditation ... LoadProhibited" in i2c_master.c) and restart the
// board. This class only toggles the two pins, so a bad link gives an error
// code, never a crash. It is a TwoWire, so the Pololu library accepts it:
//     SoftWire softWire(PIN_SDA, PIN_SCL);  softWire.beginPins();  lox.setBus(&softWire);
// =====================================================================
#include <Arduino.h>
#include <Wire.h>

class SoftWire : public TwoWire {
public:
  uint32_t errors = 0;                 // transfers that failed even after the retries
  uint32_t retried = 0;                // transfers that had to be repeated (shows a weak link)
  int      retries = 3;                // extra attempts before giving up

  SoftWire(int sdaPin, int sclPin) : TwoWire(0), _sda(sdaPin), _scl(sclPin) {}

  bool beginPins() {            // (TwoWire::begin() cannot be overridden)
    pinMode(_sda, INPUT_PULLUP | OUTPUT_OPEN_DRAIN);
    pinMode(_scl, INPUT_PULLUP | OUTPUT_OPEN_DRAIN);
    sda(1); scl(1); wait();
    recover();
    return true;
  }
  bool end() override { return true; }
  bool setClock(uint32_t hz) override { _half = hz >= 500000 ? 1 : 500000 / hz; return true; }

  void beginTransmission(uint8_t address) override { _addr = address; _txLen = 0; }
  size_t write(uint8_t b) override { if (_txLen >= sizeof(_tx)) return 0; _tx[_txLen++] = b; return 1; }
  size_t write(const uint8_t* p, size_t n) override { size_t k = 0; while (k < n && write(p[k])) k++; return k; }

  // 0 = ok, 2 = no answer to the address, 3 = data refused, 4 = a line is stuck LOW
  uint8_t endTransmission(bool) override {
    uint8_t st = 0;
    for (int attempt = 0; attempt <= retries; attempt++) {
      if (attempt > 0) { retried++; delayMicroseconds(300 * attempt); }   // short pause: the sensor may be busy
      st = sendOnce();
      if (st == 0) return 0;
    }
    errors++;
    return st;
  }
  uint8_t endTransmission() override { return endTransmission(true); }

  size_t requestFrom(uint8_t address, size_t n, bool) override {
    _rxLen = _rxPos = 0;
    if (n > sizeof(_rx)) n = sizeof(_rx);
    bool answered = false;
    for (int attempt = 0; attempt <= retries && !answered; attempt++) {
      if (attempt > 0) { retried++; delayMicroseconds(300 * attempt); }
      if (!start()) continue;
      answered = sendByte((address << 1) | 1);
      if (!answered) stop();
    }
    if (!answered) { errors++; return 0; }
    for (size_t i = 0; i < n; i++) _rx[_rxLen++] = readByte(i + 1 < n);
    stop();
    return _rxLen;
  }
  size_t requestFrom(uint8_t address, size_t n) override { return requestFrom(address, n, true); }

  int available() override { return (int)(_rxLen - _rxPos); }
  int read() override { return _rxPos < _rxLen ? _rx[_rxPos++] : -1; }
  int peek() override { return _rxPos < _rxLen ? _rx[_rxPos] : -1; }
  void flush() override {}

private:
  int _sda, _scl;
  uint32_t _half = 5;                  // half a clock period in us (5 = about 100 kHz)
  uint8_t _addr = 0, _tx[32], _rx[32];
  size_t _txLen = 0, _rxLen = 0, _rxPos = 0;

  uint8_t sendOnce() {
    if (!start()) return 4;
    uint8_t st = 0;
    if (!sendByte(_addr << 1)) st = 2;
    for (size_t i = 0; st == 0 && i < _txLen; i++) if (!sendByte(_tx[i])) st = 3;
    stop();
    return st;
  }
  void wait() { delayMicroseconds(_half); }
  void hold() { delayMicroseconds(_half / 4 + 1); }  // keep SDA still just after SCL falls (a long wire delays SCL)
  void sda(int v) { digitalWrite(_sda, v); }        // 1 = released (the pull-up makes it HIGH)
  void scl(int v) { digitalWrite(_scl, v); }
  bool sclHigh() {                                  // release SCL; the sensor may hold it for a moment
    scl(1);
    for (int i = 0; i < 500; i++) { if (digitalRead(_scl)) return true; delayMicroseconds(1); }
    return false;
  }
  void recover() {                                  // a sensor stopped in the middle of a byte holds SDA: clock it out
    for (int i = 0; i < 9 && !digitalRead(_sda); i++) { scl(0); wait(); sclHigh(); wait(); }
    scl(0); wait(); sda(0); wait(); stop();
  }
  bool start() {
    sda(1);
    if (!sclHigh()) return false;
    wait();
    if (!digitalRead(_sda)) { recover(); if (!digitalRead(_sda)) return false; }
    sda(0); wait(); scl(0); wait();
    return true;
  }
  void stop() { sda(0); wait(); sclHigh(); wait(); sda(1); wait(); }
  bool sendByte(uint8_t b) {                        // true = the sensor acknowledged
    for (int i = 0; i < 8; i++, b <<= 1) { sda(b & 0x80 ? 1 : 0); wait(); sclHigh(); wait(); scl(0); hold(); }
    sda(1); wait(); sclHigh(); wait();
    bool ack = !digitalRead(_sda);
    scl(0); wait();
    return ack;
  }
  uint8_t readByte(bool ack) {
    uint8_t b = 0;
    sda(1);
    for (int i = 0; i < 8; i++) { wait(); sclHigh(); wait(); b = (b << 1) | (digitalRead(_sda) ? 1 : 0); scl(0); hold(); }
    sda(ack ? 0 : 1); wait(); sclHigh(); wait(); scl(0); hold(); sda(1); wait();
    return b;
  }
};
