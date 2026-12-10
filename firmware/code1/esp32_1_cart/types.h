#pragma once
// Shared data types (kept in a header so the Arduino auto-prototypes can use them).
#include <stdint.h>
#include "config.h"

// One calibration point: raw counts above zero -> grams.
struct CalPt { float d; float g; };

// One saved load (one vegetable, FINISH pressed with that vegetable banked).
struct LoadRec {
  uint8_t  veg;      // button 0, 1, 2
  uint32_t grams;
  uint32_t ts;       // unix UTC, 0 = clock not set
  int8_t   product;
};

// A closed session waiting for the phone's acknowledgement (or the open session).
struct SessionRec {
  bool     used;
  char     id[24];
  uint32_t closedTs; // unix UTC of the second FINISH, 0 = unknown
  uint8_t  nLoads;
  LoadRec  loads[MAX_LOADS];
};

// Asynchronous measurement jobs on the scale (never block the loop).
enum CollectKind : uint8_t { COL_NONE = 0, COL_ZERO = 1, COL_CAL = 2 };

// Actions that wait for a stable weight before running.
enum JobKind : uint8_t { JOB_NONE = 0, JOB_VEG = 1, JOB_TARE = 2, JOB_FINISH = 3 };
