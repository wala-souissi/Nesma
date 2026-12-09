/// Every Bluetooth constant shared with the ESP32 firmware, in ONE place.
///
/// If the firmware uses other values, change them here only.
/// Full protocol: `docs/cart_ble_protocol.md`.
abstract final class CartBleConfig {
  /// The cart advertises under its cart ID, e.g. "NESMA-CART-0142".
  static const deviceNamePrefix = 'NESMA-CART-';

  /// NESMA GATT service ("NESM" = 4e45534d).
  static const serviceUuid = '4e45534d-4100-4000-8000-000000000001';

  /// Cart → phone: NOTIFY, one JSON message per notification.
  static const txCharacteristicUuid = '4e45534d-4100-4000-8000-000000000002';

  /// Phone → cart: WRITE, one JSON message per write.
  static const rxCharacteristicUuid = '4e45534d-4100-4000-8000-000000000003';

  /// Requested MTU so a message (Arabic product names are 2 bytes per
  /// letter in UTF-8) fits in one packet.
  static const requestedMtu = 247;

  static const scanTimeout = Duration(seconds: 8);
}
