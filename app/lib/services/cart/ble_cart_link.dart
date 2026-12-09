import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'cart_ble_config.dart';
import 'cart_link.dart';
import 'cart_protocol.dart';

/// The real Bluetooth Low Energy link to the ESP32 cart
/// (`docs/cart_ble_protocol.md`, constants in [CartBleConfig]).
///
/// It only moves JSON text: what the messages mean is handled by
/// `CartConnectionController`, exactly as with the test cart.
///
/// flutter_blue_plus is used under its free licence for personal,
/// educational and nonprofit use ([License.nonprofit]). A for-profit
/// product needs its commercial licence (or another BLE package: only this
/// file depends on it).
class BleCartLink implements CartLink {
  final _incoming = StreamController<String>.broadcast();
  final _lost = StreamController<void>.broadcast();
  final _assembler = JsonMessageAssembler();

  /// Carts seen in the last scan, by cart ID.
  final Map<String, BluetoothDevice> _seen = {};

  BluetoothDevice? _device;
  BluetoothCharacteristic? _rx;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _stateSub;
  bool _connected = false;

  static final _serviceUuid = Guid(CartBleConfig.serviceUuid);
  static final _txUuid = Guid(CartBleConfig.txCharacteristicUuid);
  static final _rxUuid = Guid(CartBleConfig.rxCharacteristicUuid);

  @override
  bool get isConnected => _connected;

  @override
  Stream<String> get incoming => _incoming.stream;

  @override
  Stream<void> get connectionLost => _lost.stream;

  @override
  Stream<bool> get bluetoothEnabled => FlutterBluePlus.adapterState
      .map((s) => s == BluetoothAdapterState.on)
      .distinct();

  @override
  Future<void> enableBluetooth() async {
    if (!Platform.isAndroid) return; // iOS: only the user can do it
    try {
      await FlutterBluePlus.turnOn();
    } on Exception catch (e) {
      throw CartLinkException(_describe(e));
    }
  }

  @override
  Future<List<DiscoveredCart>> scan() async {
    if (!await FlutterBluePlus.isSupported) {
      throw const CartLinkException('Bluetooth LE not supported');
    }
    final found = <String, DiscoveredCart>{};
    final sub = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final name = r.advertisementData.advName.isNotEmpty
            ? r.advertisementData.advName
            : r.device.platformName;
        if (!name.startsWith(CartBleConfig.deviceNamePrefix)) continue;
        found[name] = DiscoveredCart(name, r.rssi);
        _seen[name] = r.device;
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: CartBleConfig.scanTimeout);
      // startScan returns once started: wait for the timeout to stop it.
      await FlutterBluePlus.isScanning
          .where((scanning) => !scanning)
          .first
          .timeout(CartBleConfig.scanTimeout + const Duration(seconds: 5));
    } on TimeoutException {
      await FlutterBluePlus.stopScan();
    } on Exception catch (e) {
      throw CartLinkException(_describe(e));
    } finally {
      await sub.cancel();
    }
    return found.values.toList()
      ..sort((a, b) => b.signalStrength.compareTo(a.signalStrength));
  }

  @override
  Future<void> connect(String cartId) async {
    var device = _seen[cartId];
    if (device == null) {
      await scan();
      device = _seen[cartId];
    }
    if (device == null) {
      throw const CartLinkException('cart not found');
    }
    try {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        mtu: Platform.isAndroid ? CartBleConfig.requestedMtu : null,
      );
      final services = await device.discoverServices();
      final service = services.where((s) => s.uuid == _serviceUuid).firstOrNull;
      final tx = service?.characteristics
          .where((c) => c.uuid == _txUuid)
          .firstOrNull;
      final rx = service?.characteristics
          .where((c) => c.uuid == _rxUuid)
          .firstOrNull;
      if (tx == null || rx == null) {
        throw const CartLinkException('NESMA service not found on device');
      }

      _assembler.reset();
      _notifySub = tx.onValueReceived.listen((chunk) {
        _assembler.add(chunk).forEach(_incoming.add);
      });
      device.cancelWhenDisconnected(_notifySub!);

      _device = device;
      _rx = rx;
      _connected = true;
      _stateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected && _connected) {
          _cleanUp();
          _lost.add(null); // out of range, cart switched off...
        }
      });

      // Enabling notifications tells the cart to send "hello" and to
      // replay its unacknowledged sessions.
      await tx.setNotifyValue(true);
    } on Exception catch (e) {
      _cleanUp();
      await device.disconnect().catchError((_) {});
      throw e is CartLinkException ? e : CartLinkException(_describe(e));
    }
  }

  @override
  Future<void> disconnect() async {
    final device = _device;
    _cleanUp();
    if (device != null) {
      try {
        await device.disconnect();
      } on Exception {
        // Already gone.
      }
    }
  }

  @override
  Future<void> send(String json) async {
    final rx = _rx;
    final device = _device;
    if (!_connected || rx == null || device == null) {
      throw const CartLinkException('not connected');
    }
    final bytes = utf8.encode(json);
    try {
      await rx.write(
        bytes,
        // Longer than one packet: use a BLE "long write".
        allowLongWrite: bytes.length > device.mtuNow - 3,
      );
    } on Exception catch (e) {
      throw CartLinkException(_describe(e));
    }
  }

  void _cleanUp() {
    _connected = false;
    _notifySub?.cancel();
    _stateSub?.cancel();
    _notifySub = null;
    _stateSub = null;
    _rx = null;
    _device = null;
    _assembler.reset();
  }

  static String _describe(Exception e) => switch (e) {
    FlutterBluePlusException(:final description) => description ?? '$e',
    PlatformException(:final message) => message ?? e.code,
    _ => '$e',
  };
}
