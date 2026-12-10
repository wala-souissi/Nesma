#pragma once
#include <stdint.h>
#include <string.h>

struct ProductName { const char* app; const char* lcd; };

static const ProductName PRODUCTS[] = {
  {"بطاطا", "Potato"},
  {"طماطم", "Tomato"},
  {"فلفل", "Pepper"},
  {"برتقال", "Orange"},
  {"تمر", "Dates"},
  {"بصل", "Onion"},
  {"زيتون", "Olive"},
  {"بطيخ", "Watermelon"},
  {"فراولة", "Strawberry"},
  {"تفاح", "Apple"},
  {"عنب", "Grapes"},
  {"ليمون", "Lemon"},
  {"جزر", "Carrot"},
  {"خيار", "Cucumber"},
  {"باذنجان", "Eggplant"},
  {"ثوم", "Garlic"},
  {"خس", "Lettuce"},
  {"خوخ", "Peach"},
  {"إجاص", "Pear"},
  {"فول", "Fava bean"},
};
constexpr int N_PRODUCTS = sizeof(PRODUCTS) / sizeof(PRODUCTS[0]);

inline int productFromApp(const char* s) {
  for (int i = 0; i < N_PRODUCTS; i++) if (strcmp(PRODUCTS[i].app, s) == 0) return i;
  return -1;
}

inline int productFromLcd(const char* s) {
  for (int i = 0; i < N_PRODUCTS; i++) if (strcmp(PRODUCTS[i].lcd, s) == 0) return i;
  return -1;
}
