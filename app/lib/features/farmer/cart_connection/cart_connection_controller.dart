import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/harvest_repository.dart';
import '../../../models/app_user.dart';
import '../../../models/harvest_record.dart';
import '../../../services/app_clock.dart';
import '../../../services/cart/cart_link.dart';
import '../../../services/cart/cart_protocol.dart';
import '../../../services/cart/harvest_session.dart';
import '../../../services/cart/mock_cart.dart';
import '../../../services/cart/pending_session_store.dart';
import '../../authentication/session_controller.dart';

export '../../../services/cart/cart_link.dart' show DiscoveredCart;

enum CartLinkStatus {
  bluetoothOff,
  disconnected,
  scanning,
  connecting,
  connected,
}

enum CartNoticeKind {
  published,
  alreadyPublished,
  waitingForNetwork,
  emptySession,
  wrongCart,
  connectFailed,
  scanFailed,
  linkLost,
}

/// Last thing that happened, shown as a banner on the cart screen.
class CartNotice {
  const CartNotice(this.kind, {this.totalKg, this.detail});
  final CartNoticeKind kind;
  final double? totalKg;

  /// Technical reason from the Bluetooth stack (permission refused...).
  final String? detail;
}

/// Connection to the farmer's cart and the path from cart events to
/// Firestore:
///
///   cart JSON → [CartMessage.parse] → [HarvestSessionTracker] (no
///   duplicates, all loads present) → saved on the phone
///   ([PendingSessionStore]) → [HarvestRepository.publishSession]
///   (one label per session) → ACK to the cart (it may clear its SD card).
///
/// A session that cannot be published (no network) stays pending on the
/// phone and is retried automatically. The transport is a [CartLink]: the
/// real Bluetooth link (`BleCartLink`) or the virtual test cart
/// (`MockCartLink`). With no link the cart is shown as unavailable;
/// nothing is invented.
class CartConnectionController extends ChangeNotifier {
  CartConnectionController({
    required CartLink? link,
    required this._harvests,
    required this._clock,
    required this._session,
    required this._store,
  }) : _link = link {
    _incomingSub = link?.incoming.listen(_onRaw);
    _lostSub = link?.connectionLost.listen((_) => _onLinkLost());
    _bluetoothSub = link?.bluetoothEnabled.listen(
      _onBluetoothChanged,
      onError: (Object _) {}, // unsupported platform: stays "on"
    );
    _session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  final CartLink? _link;
  final HarvestRepository _harvests;
  final AppClock _clock;
  final SessionController _session;
  final PendingSessionStore _store;
  StreamSubscription<String>? _incomingSub;
  StreamSubscription<void>? _lostSub;
  StreamSubscription<bool>? _bluetoothSub;
  bool _bluetoothOn = true;

  static const _publishTimeout = Duration(seconds: 20);
  static const _minRetry = Duration(seconds: 15);
  static const _maxRetry = Duration(minutes: 5);

  // ---------------- state ----------------

  CartLinkStatus _status = CartLinkStatus.disconnected;
  List<DiscoveredCart> _found = const [];
  String? _connectedCartId;
  String? _firmware;
  DateTime? _lastSyncAt;
  bool _productsPendingSync = false;
  List<String> _lastProducts = const [];

  double? _liveKg;
  int? _liveProduct;
  String? _currentSession;
  List<SessionLoad> _currentLoads = const [];

  String? _farmerId;
  StoredSessions _stored = const StoredSessions();
  HarvestSessionTracker _tracker = HarvestSessionTracker();
  bool _publishing = false;
  Timer? _retryTimer;
  Duration _retryDelay = _minRetry;
  CartNotice? _notice;

  /// False when the app runs without any cart link (NESMA_CART=none).
  bool get available => _link != null;

  /// True with the virtual test cart.
  bool get simulated => _link is MockCartLink;
  MockCartDevice? get mockDevice {
    final link = _link;
    return link is MockCartLink ? link.device : null;
  }

  CartLinkStatus get status => _status;
  List<DiscoveredCart> get discoveredCarts => _found;
  String? get connectedCartId => _connectedCartId;
  String? get firmware => _firmware;
  DateTime? get lastSyncAt => _lastSyncAt;
  bool get isConnected => _status == CartLinkStatus.connected;
  bool get isBusy =>
      _status == CartLinkStatus.scanning ||
      _status == CartLinkStatus.connecting;

  /// True when the seasonal products changed and the cart has not got them.
  bool get productsPendingSync => _productsPendingSync;

  /// Live scale reading (display only).
  double? get liveKg => _liveKg;
  int? get liveProductIndex => _liveProduct;

  /// The session being harvested and its loads received so far.
  String? get currentSessionId => _currentSession;
  List<SessionLoad> get currentLoads => _currentLoads;

  List<FinishedSession> get pendingSessions => _stored.pending;
  bool get isPublishing => _publishing;
  CartNotice? get notice => _notice;

  AppUser? get _farmer {
    final u = _session.user;
    return u != null && u.isFarmer ? u : null;
  }

  // ---------------- connection ----------------

  void _onBluetoothChanged(bool on) {
    _bluetoothOn = on;
    if (!on && !isConnected && !isBusy) {
      _status = CartLinkStatus.bluetoothOff;
      _found = const [];
    } else if (on && _status == CartLinkStatus.bluetoothOff) {
      _status = CartLinkStatus.disconnected;
    }
    // When connected, turning Bluetooth off drops the link: handled by
    // connectionLost.
    notifyListeners();
  }

  /// Asks Android to turn Bluetooth on.
  Future<void> enableBluetooth() async {
    try {
      await _link?.enableBluetooth();
    } on CartLinkException catch (e) {
      _notice = CartNotice(CartNoticeKind.scanFailed, detail: e.message);
      notifyListeners();
    }
  }

  Future<void> scan({required String ownCartId}) async {
    final link = _link;
    if (isBusy || link == null || !_bluetoothOn) return;
    _status = CartLinkStatus.scanning;
    _found = const [];
    _notice = null;
    notifyListeners();
    try {
      _found = await link.scan();
    } on CartLinkException catch (e) {
      _found = const [];
      _notice = CartNotice(CartNoticeKind.scanFailed, detail: e.message);
    }
    if (_status == CartLinkStatus.scanning) {
      _status = _bluetoothOn
          ? CartLinkStatus.disconnected
          : CartLinkStatus.bluetoothOff;
    }
    notifyListeners();
  }

  /// Only the farmer's own cart may be connected.
  Future<bool> connect(String cartId, {required String ownCartId}) async {
    final link = _link;
    if (link == null || isBusy || cartId != ownCartId) return false;
    _status = CartLinkStatus.connecting;
    _connectedCartId = cartId;
    _notice = null;
    notifyListeners();
    try {
      await link.connect(cartId);
    } on CartLinkException catch (e) {
      _status = CartLinkStatus.disconnected;
      _connectedCartId = null;
      _notice = CartNotice(CartNoticeKind.connectFailed, detail: e.message);
      notifyListeners();
      return false;
    }
    // The cart's "hello" may already have refused it (wrong cart).
    if (!link.isConnected) {
      _markDisconnected();
      return false;
    }
    _status = CartLinkStatus.connected;
    notifyListeners();
    await _sendProducts();
    unawaited(_publishPending());
    return true;
  }

  Future<void> disconnect() async {
    await _link?.disconnect();
    _markDisconnected();
  }

  void _markDisconnected() {
    _status = _bluetoothOn
        ? CartLinkStatus.disconnected
        : CartLinkStatus.bluetoothOff;
    _connectedCartId = null;
    _firmware = null;
    _liveKg = null;
    _liveProduct = null;
    notifyListeners();
  }

  void _onLinkLost() {
    if (_status != CartLinkStatus.connected) return;
    _notice = const CartNotice(CartNoticeKind.linkLost);
    _markDisconnected();
  }

  /// Sends the three seasonal products to the cart (button order).
  Future<void> _sendProducts() async {
    final farmer = _farmer;
    if (farmer == null || !isConnected) return;
    try {
      await _send(
        ConfigMessage(
          farmer.selectedProducts,
          time: _clock.now(),
          worker: farmer.fullName.isEmpty ? null : farmer.fullName,
        ),
      );
      _productsPendingSync = false;
      _lastSyncAt = _clock.now();
    } on CartLinkException {
      _productsPendingSync = true;
    }
    notifyListeners();
  }

  Future<void> _send(PhoneMessage message) async {
    final link = _link;
    if (link == null || !link.isConnected) {
      throw const CartLinkException('not connected');
    }
    await link.send(message.encode());
  }

  // ---------------- account changes ----------------

  void _onSessionChanged() {
    final farmer = _farmer;
    final id = farmer?.uid;

    final device = mockDevice;
    if (device != null) device.cartId = farmer?.cartId ?? '';

    if (id != _farmerId) {
      _farmerId = id;
      unawaited(_link?.disconnect());
      _resetState();
      if (id != null) unawaited(_loadStored(id));
      return;
    }

    // Season products changed: send them now, or flag them for later.
    final products = farmer?.selectedProducts ?? const <String>[];
    if (!listEquals(products, _lastProducts)) {
      _lastProducts = List.of(products);
      if (isConnected) {
        unawaited(_sendProducts());
      } else {
        _productsPendingSync = true;
        notifyListeners();
      }
    }
  }

  void _resetState() {
    _retryTimer?.cancel();
    _status = _bluetoothOn
        ? CartLinkStatus.disconnected
        : CartLinkStatus.bluetoothOff;
    _found = const [];
    _connectedCartId = null;
    _firmware = null;
    _lastSyncAt = null;
    _productsPendingSync = false;
    _lastProducts = List.of(_farmer?.selectedProducts ?? const <String>[]);
    _liveKg = null;
    _liveProduct = null;
    _currentSession = null;
    _currentLoads = const [];
    _stored = const StoredSessions();
    _tracker = HarvestSessionTracker();
    _notice = null;
    _retryDelay = _minRetry;
    notifyListeners();
  }

  Future<void> _loadStored(String farmerId) async {
    final stored = await _store.load(farmerId);
    if (_farmerId != farmerId) return;
    _stored = stored;
    _tracker = HarvestSessionTracker(
      finishedSessionIds: [
        ...stored.published,
        for (final s in stored.pending) s.sessionId,
      ],
    );
    notifyListeners();
    unawaited(_publishPending());
  }

  /// Called on sign-out from the profile screen.
  void reset() {
    unawaited(_link?.disconnect());
    _resetState();
  }

  // ---------------- cart events ----------------

  void _onRaw(String raw) {
    final message = CartMessage.parse(raw);
    if (message == null) return; // malformed: never saved
    final farmer = _farmer;
    if (farmer == null) return;

    switch (message) {
      case HelloMessage(:final cartId, firmware: final fw):
        if (cartId != farmer.cartId) {
          _notice = const CartNotice(CartNoticeKind.wrongCart);
          unawaited(disconnect());
          return;
        }
        _firmware = fw;
        notifyListeners();

      case WeightUpdate(:final kg, :final sessionId, :final productIndex):
        _liveKg = kg;
        _liveProduct = productIndex;
        if (sessionId != null && sessionId != _currentSession) {
          _currentSession = sessionId;
          _currentLoads = _tracker.loadsOf(sessionId);
        }
        notifyListeners();

      case LoadMessage() || FinishMessage():
        _track(message, farmer);
    }
  }

  void _track(CartMessage message, AppUser farmer) {
    final result = _tracker.apply(
      message,
      cartId: farmer.cartId ?? '',
      products: farmer.selectedProducts,
      receivedAt: _clock.now(),
    );
    switch (result) {
      case TrackLoadAdded():
        final session = (message as LoadMessage).sessionId;
        _currentSession = session;
        _currentLoads = _tracker.loadsOf(session);
        notifyListeners();

      case TrackSessionComplete(:final session):
        if (_currentSession == session.sessionId) {
          _currentSession = null;
          _currentLoads = const [];
        }
        if (session.loads.isEmpty) {
          // FINISH without any load: nothing to publish.
          _notice = const CartNotice(CartNoticeKind.emptySession);
          unawaited(
            _markPublished(session.sessionId)
                .then((_) => _trySend(AckMessage(session.sessionId))),
          );
          return;
        }
        _stored = StoredSessions(
          pending: [..._stored.pending, session],
          published: _stored.published,
        );
        notifyListeners();
        unawaited(_persist().then((_) => _publishPending()));

      case TrackSessionIncomplete(:final sessionId):
        unawaited(_trySend(ResendMessage(sessionId)));

      case TrackAlreadyFinished(:final sessionId):
        // The cart repeats a FINISH we already handled. If it is in the
        // cloud, acknowledge again (our first ACK may have been lost).
        if (_stored.published.contains(sessionId)) {
          unawaited(_trySend(AckMessage(sessionId)));
        }

      case TrackIgnored():
        break;
    }
  }

  Future<void> _trySend(PhoneMessage message) async {
    try {
      await _send(message);
    } on CartLinkException {
      // Not connected: the cart replays its SD card at the next connection.
    }
  }

  // ---------------- publication ----------------

  /// Publishes every pending session, oldest first. Safe to call often.
  Future<void> retryNow() => _publishPending();

  Future<void> _publishPending() async {
    final farmer = _farmer;
    if (_publishing || farmer == null || !farmer.isFarmerConfigured) return;
    if (_stored.pending.isEmpty) return;
    _retryTimer?.cancel();
    _publishing = true;
    notifyListeners();
    try {
      for (final session in List.of(_stored.pending)) {
        final outcome = await _harvests
            .publishSession(
              farmer: farmer,
              sessionId: session.sessionId,
              records: _recordsOf(farmer, session),
              serverNow: _clock.now(),
            )
            .timeout(_publishTimeout);
        if (_farmerId != farmer.uid) return; // signed out meanwhile
        await _markPublished(session.sessionId);
        _notice = outcome == PublishOutcome.published
            ? CartNotice(CartNoticeKind.published, totalKg: session.totalKg)
            : const CartNotice(CartNoticeKind.alreadyPublished);
        unawaited(_trySend(AckMessage(session.sessionId)));
      }
      _retryDelay = _minRetry;
    } catch (_) {
      // Offline, timeout or server refusal: keep it on the phone and retry.
      if (_farmerId == farmer.uid) {
        _notice = const CartNotice(CartNoticeKind.waitingForNetwork);
        _retryTimer?.cancel();
        _retryTimer = Timer(_retryDelay, _publishPending);
        final next = _retryDelay * 2;
        _retryDelay = next > _maxRetry ? _maxRetry : next;
      }
    } finally {
      _publishing = false;
      notifyListeners();
    }
  }

  List<HarvestRecord> _recordsOf(AppUser farmer, FinishedSession session) => [
    for (final load in session.loads)
      HarvestRecord(
        id: '', // decided by the repository (deterministic)
        farmerId: farmer.uid,
        productName: load.productName,
        quantity: load.kg,
        harvestedAt: load.harvestedAt,
        cartId: farmer.cartId ?? session.cartId,
        sessionId: session.sessionId,
        isSynced: false,
      ),
  ];

  Future<void> _markPublished(String sessionId) async {
    final published = [..._stored.published, sessionId];
    final overflow = published.length - StoredSessions.maxPublishedIds;
    _stored = StoredSessions(
      pending: [
        for (final s in _stored.pending)
          if (s.sessionId != sessionId) s,
      ],
      published: overflow > 0 ? published.sublist(overflow) : published,
    );
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final id = _farmerId;
    if (id != null) await _store.save(id, _stored);
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _incomingSub?.cancel();
    _lostSub?.cancel();
    _bluetoothSub?.cancel();
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
