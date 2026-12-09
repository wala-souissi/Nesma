/// A cart seen during a scan.
class DiscoveredCart {
  const DiscoveredCart(this.cartId, this.signalStrength);
  final String cartId;

  /// RSSI in dBm (closer to 0 = nearer).
  final int signalStrength;
}

class CartLinkException implements Exception {
  const CartLinkException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The transport to a cart. It only moves raw JSON text: parsing and all
/// the harvest logic live in `CartConnectionController`, so the mock cart
/// and the real Bluetooth link behave exactly the same for the app.
///
/// Implementations: `MockCartLink` (virtual cart) and, next, the
/// `flutter_blue_plus` link using `CartBleConfig`.
abstract interface class CartLink {
  /// True while the phone's Bluetooth is on.
  Stream<bool> get bluetoothEnabled;

  /// Asks the system to turn Bluetooth on (Android shows a dialog).
  Future<void> enableBluetooth();

  /// Throws [CartLinkException] (Bluetooth off, permission refused...).
  Future<List<DiscoveredCart>> scan();

  /// Throws [CartLinkException] if the cart cannot be reached.
  Future<void> connect(String cartId);
  Future<void> disconnect();
  bool get isConnected;

  /// Messages from the cart, one JSON object per event.
  Stream<String> get incoming;

  /// Fires when the link drops on its own (out of range, cart off).
  Stream<void> get connectionLost;

  /// Throws [CartLinkException] when not connected.
  Future<void> send(String json);
}
