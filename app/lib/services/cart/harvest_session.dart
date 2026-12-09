import 'cart_protocol.dart';

/// One weighed load of a session, with its product name already resolved.
class SessionLoad {
  const SessionLoad({
    required this.seq,
    required this.productIndex,
    required this.productName,
    required this.kg,
    required this.harvestedAt,
  });

  final int seq;
  final int productIndex;
  final String productName;
  final double kg;

  /// Cart RTC time, or the phone time when the load arrived (RTC not set).
  final DateTime harvestedAt;

  Map<String, Object> toJson() => {
    'seq': seq,
    'product': productIndex,
    'name': productName,
    'kg': kg,
    'at': harvestedAt.millisecondsSinceEpoch,
  };

  static SessionLoad fromJson(Map<String, dynamic> j) => SessionLoad(
    seq: j['seq'] as int,
    productIndex: j['product'] as int,
    productName: j['name'] as String,
    kg: (j['kg'] as num).toDouble(),
    harvestedAt: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
  );
}

/// A session closed by FINISH, waiting to be published (or already done).
class FinishedSession {
  const FinishedSession({
    required this.sessionId,
    required this.cartId,
    required this.loads,
  });

  final String sessionId;
  final String cartId;

  /// Sorted by [SessionLoad.seq].
  final List<SessionLoad> loads;

  double get totalKg => loads.fold(0, (s, l) => s + l.kg);

  Map<String, Object> toJson() => {
    'session': sessionId,
    'cart': cartId,
    'loads': [for (final l in loads) l.toJson()],
  };

  static FinishedSession fromJson(Map<String, dynamic> j) => FinishedSession(
    sessionId: j['session'] as String,
    cartId: j['cart'] as String,
    loads: [
      for (final l in j['loads'] as List)
        SessionLoad.fromJson(l as Map<String, dynamic>),
    ],
  );
}

/// What happened when a cart message was applied.
sealed class TrackResult {
  const TrackResult();
}

/// Nothing to do (live weight, duplicate load, unknown session...).
final class TrackIgnored extends TrackResult {
  const TrackIgnored();
}

final class TrackLoadAdded extends TrackResult {
  const TrackLoadAdded(this.load);
  final SessionLoad load;
}

/// FINISH with every load received: publish it.
final class TrackSessionComplete extends TrackResult {
  const TrackSessionComplete(this.session);
  final FinishedSession session;
}

/// FINISH but some loads never arrived: ask the cart to resend them.
final class TrackSessionIncomplete extends TrackResult {
  const TrackSessionIncomplete(this.sessionId, {required this.missing});
  final String sessionId;
  final int missing;
}

/// FINISH of a session already handled (repeated FINISH, SD replay).
final class TrackAlreadyFinished extends TrackResult {
  const TrackAlreadyFinished(this.sessionId);
  final String sessionId;
}

/// Turns the cart's event stream into finished sessions.
///
/// - A load is identified by (session, seq): duplicates are dropped.
/// - A session is complete only when FINISH arrives AND all its loads have
///   been received; it is then reported once. Any later FINISH for it
///   returns [TrackAlreadyFinished], so one session gives one label.
/// - Pure logic (no I/O), unit tested in `test/cart_session_test.dart`.
class HarvestSessionTracker {
  HarvestSessionTracker({Iterable<String> finishedSessionIds = const []})
    : _finished = {...finishedSessionIds};

  final Map<String, Map<int, SessionLoad>> _open = {};
  final Set<String> _finished;

  bool isFinished(String sessionId) => _finished.contains(sessionId);

  /// Loads received so far for an open session, in order.
  List<SessionLoad> loadsOf(String sessionId) {
    final m = _open[sessionId];
    if (m == null) return const [];
    return m.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
  }

  /// [products] are the farmer's current products, used only when the
  /// cart did not send the product name. [receivedAt] replaces a missing
  /// cart RTC time.
  TrackResult apply(
    CartMessage message, {
    required String cartId,
    required List<String> products,
    required DateTime receivedAt,
  }) {
    switch (message) {
      case LoadMessage m:
        if (_finished.contains(m.sessionId)) return const TrackIgnored();
        final loads = _open.putIfAbsent(m.sessionId, () => {});
        if (loads.containsKey(m.seq)) return const TrackIgnored();
        final name =
            m.productName ??
            (m.productIndex < products.length
                ? products[m.productIndex]
                : null);
        if (name == null) return const TrackIgnored();
        final load = SessionLoad(
          seq: m.seq,
          productIndex: m.productIndex,
          productName: name,
          kg: m.kg,
          harvestedAt: m.cartTime ?? receivedAt,
        );
        loads[m.seq] = load;
        return TrackLoadAdded(load);

      case FinishMessage m:
        if (_finished.contains(m.sessionId)) {
          return TrackAlreadyFinished(m.sessionId);
        }
        final received = loadsOf(m.sessionId);
        if (received.length < m.loadCount) {
          return TrackSessionIncomplete(
            m.sessionId,
            missing: m.loadCount - received.length,
          );
        }
        _finished.add(m.sessionId);
        _open.remove(m.sessionId);
        return TrackSessionComplete(
          FinishedSession(
            sessionId: m.sessionId,
            cartId: cartId,
            loads: received,
          ),
        );

      case HelloMessage() || WeightUpdate():
        return const TrackIgnored();
    }
  }
}
