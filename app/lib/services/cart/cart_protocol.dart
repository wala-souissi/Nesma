import 'dart:convert';

/// The JSON messages exchanged with the cart (see
/// `docs/cart_ble_protocol.md`). Pure Dart: shared by the mock cart, the
/// real BLE link and the tests.
///
/// Anything malformed is rejected by [CartMessage.parse] (returns null), so
/// a corrupted packet can never create a harvest record.

/// Unix time before which a cart timestamp is considered "RTC not set".
const _minValidCartTime = 1704067200; // 2024-01-01

final _sessionIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Messages sent by the cart.
sealed class CartMessage {
  const CartMessage();

  static CartMessage? parse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic>) return null;
      return switch (j['type']) {
        'hello' => HelloMessage._from(j),
        'weight_update' => WeightUpdate._from(j),
        'load' => LoadMessage._from(j),
        'finish' => FinishMessage._from(j),
        _ => null,
      };
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  String encode();
}

/// Sent right after the phone connects.
final class HelloMessage extends CartMessage {
  const HelloMessage({
    required this.cartId,
    this.firmware = '',
    this.pendingSessions = 0,
  });

  final String cartId;
  final String firmware;

  /// Finished sessions on the SD card not acknowledged yet.
  final int pendingSessions;

  static HelloMessage? _from(Map<String, dynamic> j) {
    final cart = j['cart'];
    if (cart is! String || cart.isEmpty) return null;
    return HelloMessage(
      cartId: cart,
      firmware: (j['fw'] as String?) ?? '',
      pendingSessions: (j['pending'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  String encode() => jsonEncode({
    'type': 'hello',
    'cart': cartId,
    'fw': firmware,
    'pending': pendingSessions,
  });
}

/// Live scale reading, for display only (never saved).
final class WeightUpdate extends CartMessage {
  const WeightUpdate({required this.kg, this.sessionId, this.productIndex});

  final double kg;
  final String? sessionId;

  /// Selected product button (0..2), null when none is selected.
  final int? productIndex;

  static WeightUpdate? _from(Map<String, dynamic> j) {
    final kg = _number(j['kg']);
    if (kg == null) return null;
    final p = j['product'];
    final s = j['session'];
    return WeightUpdate(
      kg: kg,
      sessionId: s is String && _sessionIdPattern.hasMatch(s) ? s : null,
      productIndex: p is int && p >= 0 && p <= 2 ? p : null,
    );
  }

  @override
  String encode() => jsonEncode({
    'type': 'weight_update',
    'session': ?sessionId,
    'product': ?productIndex,
    'kg': kg,
  });
}

/// One closed load: the weight added for one product. This is what gets
/// saved as a harvest record.
final class LoadMessage extends CartMessage {
  const LoadMessage({
    required this.sessionId,
    required this.seq,
    required this.productIndex,
    required this.kg,
    this.productName,
    this.cartTime,
  });

  final String sessionId;

  /// Event number inside the session (1, 2, 3 ...). Used to drop duplicates.
  final int seq;
  final int productIndex;

  /// Product name the cart was configured with when the load was weighed.
  final String? productName;
  final double kg;

  /// Cart RTC time, null when the RTC was not set.
  final DateTime? cartTime;

  static LoadMessage? _from(Map<String, dynamic> j) {
    final s = j['session'];
    final seq = j['seq'];
    final p = j['product'];
    final kg = _number(j['kg']);
    if (s is! String || !_sessionIdPattern.hasMatch(s)) return null;
    if (seq is! int || seq < 1) return null;
    if (p is! int || p < 0 || p > 2) return null;
    if (kg == null || kg <= 0 || kg >= 1000) return null;
    final name = j['name'];
    return LoadMessage(
      sessionId: s,
      seq: seq,
      productIndex: p,
      productName: name is String && name.trim().isNotEmpty
          ? name.trim()
          : null,
      kg: kg,
      cartTime: _time(j['ts']),
    );
  }

  @override
  String encode() => jsonEncode({
    'type': 'load',
    'session': sessionId,
    'seq': seq,
    'product': productIndex,
    'name': ?productName,
    'kg': kg,
    'ts': ?_unix(cartTime),
  });
}

/// FINISH pressed: the session is complete with [loadCount] loads.
/// May be received several times (button pressed again, SD replay).
final class FinishMessage extends CartMessage {
  const FinishMessage({
    required this.sessionId,
    required this.seq,
    required this.loadCount,
    this.cartTime,
  });

  final String sessionId;
  final int seq;
  final int loadCount;
  final DateTime? cartTime;

  static FinishMessage? _from(Map<String, dynamic> j) {
    final s = j['session'];
    final seq = j['seq'];
    final n = j['loads'];
    if (s is! String || !_sessionIdPattern.hasMatch(s)) return null;
    if (seq is! int || seq < 1) return null;
    if (n is! int || n < 0) return null;
    return FinishMessage(
      sessionId: s,
      seq: seq,
      loadCount: n,
      cartTime: _time(j['ts']),
    );
  }

  @override
  String encode() => jsonEncode({
    'type': 'finish',
    'session': sessionId,
    'seq': seq,
    'loads': loadCount,
    'ts': ?_unix(cartTime),
  });
}

/// Messages sent by the phone.
sealed class PhoneMessage {
  const PhoneMessage();

  static PhoneMessage? parse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic>) return null;
      final type = j['type'];
      if (type == 'config') {
        final list = j['products'];
        if (list is! List || list.length != 3) return null;
        final worker = j['worker'];
        return ConfigMessage(
          list.map((e) => e.toString()).toList(),
          time: _time(j['time']),
          worker: worker is String && worker.trim().isNotEmpty
              ? worker.trim()
              : null,
        );
      }
      final s = j['session'];
      if (s is! String || !_sessionIdPattern.hasMatch(s)) return null;
      return switch (type) {
        'ack' => AckMessage(s),
        'resend' => ResendMessage(s),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  String encode();
}

/// The farmer's three seasonal products, in button order, and the current
/// time (server-corrected) so a cart without an RTC module can date its
/// loads, even those weighed later while out of range. [worker] is the
/// logged-in farmer's name: the cart writes it in its SD card records.
final class ConfigMessage extends PhoneMessage {
  const ConfigMessage(this.products, {this.time, this.worker});
  final List<String> products;
  final DateTime? time;
  final String? worker;

  @override
  String encode() => jsonEncode({
    'type': 'config',
    'products': products,
    'time': ?_unix(time),
    'worker': ?worker,
  });
}

/// The session is safely stored in the cloud: the cart may delete it from
/// its SD card.
final class AckMessage extends PhoneMessage {
  const AckMessage(this.sessionId);
  final String sessionId;

  @override
  String encode() => jsonEncode({'type': 'ack', 'session': sessionId});
}

/// Loads are missing for this session: send all its events again.
final class ResendMessage extends PhoneMessage {
  const ResendMessage(this.sessionId);
  final String sessionId;

  @override
  String encode() => jsonEncode({'type': 'resend', 'session': sessionId});
}

/// Rebuilds JSON messages from BLE notifications.
///
/// The protocol sends one message per notification, but if the firmware
/// ever sends a message longer than the MTU it arrives in several chunks.
/// Chunks are joined until they form a complete JSON object.
class JsonMessageAssembler {
  static const _maxBytes = 2048;
  final List<int> _buffer = [];

  /// Returns the complete messages contained in [chunk] (usually 0 or 1).
  List<String> add(List<int> chunk) {
    if (_buffer.isNotEmpty) {
      final joined = _complete([..._buffer, ...chunk]);
      if (joined != null) {
        _buffer.clear();
        return [joined];
      }
      // A new complete message: the previous fragment was garbage.
      final alone = _complete(chunk);
      if (alone != null) {
        _buffer.clear();
        return [alone];
      }
      _buffer.addAll(chunk);
      if (_buffer.length > _maxBytes) _buffer.clear();
      return const [];
    }
    final alone = _complete(chunk);
    if (alone != null) return [alone];
    _buffer.addAll(chunk);
    return const [];
  }

  void reset() => _buffer.clear();

  static String? _complete(List<int> bytes) {
    try {
      final text = utf8.decode(bytes).trim();
      if (!text.startsWith('{') || !text.endsWith('}')) return null;
      return jsonDecode(text) is Map ? text : null;
    } on FormatException {
      return null;
    }
  }
}

double? _number(Object? v) {
  if (v is! num) return null;
  final d = v.toDouble();
  return d.isFinite ? d : null;
}

DateTime? _time(Object? v) {
  if (v is! int || v < _minValidCartTime) return null;
  return DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true).toLocal();
}

int? _unix(DateTime? t) => t == null ? null : t.millisecondsSinceEpoch ~/ 1000;
