import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cart_ble_config.dart';
import 'cart_link.dart';
import 'cart_protocol.dart';

/// A VIRTUAL cart for testing without hardware. It is not random: it only
/// does what the tester presses in the "test cart" panel, and it follows
/// the same rules the ESP32 firmware must follow
/// (`docs/cart_ble_protocol.md`):
///
/// - pressing a product button opens a load for that product;
/// - pressing another product, TARE or FINISH closes the load with the
///   weight added since it was opened (if at least [minLoadKg]);
/// - FINISH closes the session; pressing it again repeats the same FINISH;
/// - every load/finish is kept on the "SD card" until the phone sends ACK,
///   and is replayed after each reconnection (offline harvesting).
class MockCartDevice extends ChangeNotifier {
  MockCartDevice({required this._now});

  final DateTime Function() _now;

  static const minLoadKg = 0.05;
  static const firmware = 'mock-1.0';

  /// The virtual cart takes the signed-in farmer's cart ID.
  String cartId = '';

  /// Products received from the phone (config message).
  List<String> products = const [];

  bool _inRange = true;
  int? _selected;
  double _scaleKg = 0;
  double _openedAtKg = 0;
  String? _sessionId;
  int _seq = 0;
  int _loadCount = 0;
  String? _lastFinishedSession;

  /// Unacknowledged sessions: id -> events (JSON), like the SD card.
  final Map<String, List<String>> _sd = {};

  void Function(String json)? _out;
  void Function()? _onLost;

  bool get inRange => _inRange;
  bool get isLinked => _out != null;
  int? get selectedProduct => _selected;
  double get scaleKg => _scaleKg;
  String? get sessionId => _sessionId;
  int get storedSessions => _sd.length;

  // ---------------- physical buttons ----------------

  void pressProduct(int index) {
    _closeLoad();
    _sessionId ??= _newSessionId();
    _selected = index;
    _openedAtKg = _scaleKg;
    _sendWeight();
    notifyListeners();
  }

  void addKg(double kg) {
    _scaleKg = _round(_scaleKg + kg);
    _sendWeight();
    notifyListeners();
  }

  /// Empty the cart: the current load is closed, the scale goes back to 0.
  void tare() {
    _closeLoad();
    _scaleKg = 0;
    _openedAtKg = 0;
    _sendWeight();
    notifyListeners();
  }

  void pressFinish() {
    final session = _sessionId;
    if (session == null) {
      // FINISH pressed again: repeat the last FINISH if not acknowledged.
      final last = _lastFinishedSession;
      final events = last == null ? null : _sd[last];
      if (events != null && events.isNotEmpty) _transmit(events.last);
      return;
    }
    _closeLoad();
    _emit(
      session,
      FinishMessage(
        sessionId: session,
        seq: ++_seq,
        loadCount: _loadCount,
        cartTime: _now(),
      ).encode(),
    );
    _lastFinishedSession = session;
    _sessionId = null;
    _selected = null;
    _seq = 0;
    _loadCount = 0;
    _sendWeight();
    notifyListeners();
  }

  /// Walk away from / come back to the cart.
  void setInRange(bool value) {
    if (_inRange == value) return;
    _inRange = value;
    if (!value && _out != null) {
      final lost = _onLost;
      detach();
      lost?.call();
    }
    notifyListeners();
  }

  // ---------------- link side ----------------

  void attach({
    required void Function(String json) out,
    required void Function() onLost,
  }) {
    _out = out;
    _onLost = onLost;
    _transmit(
      HelloMessage(
        cartId: cartId,
        firmware: firmware,
        pendingSessions: _sd.length,
      ).encode(),
    );
    // Replay everything not acknowledged (harvested while disconnected).
    for (final events in _sd.values.toList()) {
      events.forEach(_transmit);
    }
    _sendWeight();
    notifyListeners();
  }

  void detach() {
    _out = null;
    _onLost = null;
    notifyListeners();
  }

  void receive(String raw) {
    switch (PhoneMessage.parse(raw)) {
      case ConfigMessage(:final products):
        this.products = List.unmodifiable(products);
      case AckMessage(:final sessionId):
        _sd.remove(sessionId);
      case ResendMessage(:final sessionId):
        _sd[sessionId]?.toList().forEach(_transmit);
      case null:
        break;
    }
    notifyListeners();
  }

  // ---------------- internals ----------------

  void _closeLoad() {
    final session = _sessionId;
    final product = _selected;
    if (session == null || product == null) return;
    final kg = _round(_scaleKg - _openedAtKg);
    _openedAtKg = _scaleKg;
    if (kg < minLoadKg) return;
    _loadCount++;
    _emit(
      session,
      LoadMessage(
        sessionId: session,
        seq: ++_seq,
        productIndex: product,
        productName: product < products.length ? products[product] : null,
        kg: kg,
        cartTime: _now(),
      ).encode(),
    );
  }

  void _emit(String session, String json) {
    (_sd[session] ??= []).add(json);
    _transmit(json);
  }

  void _sendWeight() => _transmit(
    WeightUpdate(
      kg: _scaleKg,
      sessionId: _sessionId,
      productIndex: _selected,
    ).encode(),
  );

  void _transmit(String json) => _out?.call(json);

  String _newSessionId() {
    final number = cartId.replaceFirst(CartBleConfig.deviceNamePrefix, '');
    return '$number-${_now().millisecondsSinceEpoch.toRadixString(36)}';
  }

  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
}

/// [CartLink] talking to a [MockCartDevice] inside the app.
class MockCartLink implements CartLink {
  MockCartLink(this.device, {this.latency = const Duration(milliseconds: 700)});

  final MockCartDevice device;

  /// Fake radio delay for scan/connect (zero in tests).
  final Duration latency;

  final _incoming = StreamController<String>.broadcast();
  final _lost = StreamController<void>.broadcast();
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  /// The virtual cart needs no Bluetooth.
  @override
  Stream<bool> get bluetoothEnabled => Stream.value(true);

  @override
  Future<void> enableBluetooth() async {}

  @override
  Stream<String> get incoming => _incoming.stream;

  @override
  Stream<void> get connectionLost => _lost.stream;

  @override
  Future<List<DiscoveredCart>> scan() async {
    await Future<void>.delayed(latency);
    if (!device.inRange || device.cartId.isEmpty) return const [];
    return [DiscoveredCart(device.cartId, -55)];
  }

  @override
  Future<void> connect(String cartId) async {
    await Future<void>.delayed(latency);
    if (!device.inRange || cartId != device.cartId) {
      throw const CartLinkException('cart not reachable');
    }
    _connected = true;
    device.attach(
      out: _incoming.add,
      onLost: () {
        _connected = false;
        _lost.add(null);
      },
    );
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    device.detach();
  }

  @override
  Future<void> send(String json) async {
    if (!_connected) throw const CartLinkException('not connected');
    device.receive(json);
  }
}
