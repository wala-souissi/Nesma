/// Runtime configuration.
///
/// By default the app uses Firebase. Demo mode uses the in-memory demo data
/// in `lib/data/demo/` (nothing is sent to Firebase) and shows the
/// "⏩ نهار زايد" button to test label expiry without waiting seven days:
///
///   flutter run --dart-define=NESMA_DEMO=true
///
/// The cart link is chosen with NESMA_CART (default: real Bluetooth):
///
///   flutter run                                 # real cart over BLE
///   flutter run --dart-define=NESMA_CART=mock   # virtual test cart
///
/// The test cart is clearly labelled in the app. It has no Bluetooth, but
/// what you harvest with it is really saved and published (in Firebase
/// mode). Demo mode always uses it.
abstract final class AppConfig {
  /// Not final so tests can switch to demo mode.
  static bool demoMode = const bool.fromEnvironment('NESMA_DEMO');

  static const _cart = String.fromEnvironment('NESMA_CART');

  static CartMode get cartMode {
    if (_cart == 'mock' || demoMode) return CartMode.mock;
    if (_cart == 'none') return CartMode.none;
    return CartMode.ble;
  }
}

enum CartMode {
  /// Real ESP32 cart over Bluetooth Low Energy.
  ble,

  /// Virtual cart driven from the test panel.
  mock,

  /// No cart link (the cart tab says so).
  none,
}
