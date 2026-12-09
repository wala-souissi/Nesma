import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nesma/data/auth_repository.dart';
import 'package:nesma/data/harvest_repository.dart';
import 'package:nesma/features/authentication/session_controller.dart';
import 'package:nesma/features/farmer/cart_connection/cart_connection_controller.dart';
import 'package:nesma/models/app_user.dart';
import 'package:nesma/models/harvest_label.dart';
import 'package:nesma/models/harvest_record.dart';
import 'package:nesma/services/app_clock.dart';
import 'package:nesma/services/cart/cart_link.dart';
import 'package:nesma/services/cart/cart_protocol.dart';
import 'package:nesma/services/cart/harvest_session.dart';
import 'package:nesma/services/cart/mock_cart.dart';
import 'package:nesma/services/cart/pending_session_store.dart';

const _products = ['طماطم', 'فلفل', 'بصل'];
const _cart = 'NESMA-CART-0142';

void main() {
  group('protocol', () {
    test('encode/parse round trip', () {
      final t = DateTime(2026, 12, 8, 9, 30);
      final load = LoadMessage(
        sessionId: '0142-abc',
        seq: 2,
        productIndex: 1,
        productName: 'فلفل',
        kg: 3.25,
        cartTime: t,
      );
      final back = CartMessage.parse(load.encode()) as LoadMessage;
      expect(back.sessionId, '0142-abc');
      expect(back.seq, 2);
      expect(back.productIndex, 1);
      expect(back.productName, 'فلفل');
      expect(back.kg, 3.25);
      expect(back.cartTime, t);

      final cfg = PhoneMessage.parse(
        ConfigMessage(_products, time: t, worker: 'Amira Ben Salah').encode(),
      );
      expect((cfg as ConfigMessage).products, _products);
      expect(cfg.time, t);
      expect(cfg.worker, 'Amira Ben Salah');
      // an old cart or message without a worker still parses
      final noWorker = PhoneMessage.parse(ConfigMessage(_products).encode());
      expect((noWorker as ConfigMessage).worker, isNull);
    });

    test('malformed messages are rejected', () {
      for (final raw in [
        'not json',
        '[]',
        '{"type":"unknown"}',
        '{"type":"load","session":"s1","seq":1,"product":0,"kg":-2}',
        '{"type":"load","session":"s1","seq":1,"product":0,"kg":5000}',
        '{"type":"load","session":"s1","seq":1,"product":3,"kg":2}',
        '{"type":"load","session":"s1","seq":0,"product":0,"kg":2}',
        '{"type":"load","session":"bad/id","seq":1,"product":0,"kg":2}',
        '{"type":"load","session":"s1","seq":"1","product":0,"kg":2}',
        '{"type":"finish","session":"s1","seq":2}',
      ]) {
        expect(CartMessage.parse(raw), isNull, reason: raw);
      }
    });

    test('assembler: whole, split and corrupted notifications', () {
      final a = JsonMessageAssembler();
      const msg = '{"type":"finish","session":"s1","seq":2,"loads":1}';
      final bytes = utf8.encode(msg);

      expect(a.add(bytes), [msg]);

      // Split in two packets (message longer than the MTU).
      expect(a.add(bytes.sublist(0, 20)), isEmpty);
      expect(a.add(bytes.sublist(20)), [msg]);

      // A lost fragment is dropped when the next full message arrives.
      expect(a.add(bytes.sublist(0, 10)), isEmpty);
      expect(a.add(bytes), [msg]);

      // Arabic split inside a 2-byte letter.
      final ar = utf8.encode(
        '{"type":"config","products":["طماطم","فلفل","بصل"]}',
      );
      expect(a.add(ar.sublist(0, 31)), isEmpty);
      expect(a.add(ar.sublist(31)), hasLength(1));
    });

    test('RTC not set: no cart time', () {
      final m = CartMessage.parse(
        '{"type":"load","session":"s1","seq":1,"product":0,"kg":2,"ts":12}',
      );
      expect((m as LoadMessage).cartTime, isNull);
    });
  });

  group('session tracker', () {
    final now = DateTime(2026, 12, 8, 10);
    TrackResult apply(HarvestSessionTracker t, CartMessage m) =>
        t.apply(m, cartId: _cart, products: _products, receivedAt: now);

    LoadMessage load(int seq, int product, double kg, {String? name}) =>
        LoadMessage(
          sessionId: 's1',
          seq: seq,
          productIndex: product,
          productName: name,
          kg: kg,
        );

    test('duplicates are dropped and FINISH is reported once', () {
      final t = HarvestSessionTracker();
      expect(apply(t, load(1, 0, 4)), isA<TrackLoadAdded>());
      expect(apply(t, load(1, 0, 4)), isA<TrackIgnored>()); // replay
      expect(apply(t, load(2, 2, 1.5, name: 'بصل')), isA<TrackLoadAdded>());

      const finish = FinishMessage(sessionId: 's1', seq: 3, loadCount: 2);
      final done = apply(t, finish) as TrackSessionComplete;
      expect(done.session.loads.map((l) => l.productName), ['طماطم', 'بصل']);
      expect(done.session.totalKg, 5.5);
      // RTC missing: phone time is used.
      expect(done.session.loads.first.harvestedAt, now);

      expect(apply(t, finish), isA<TrackAlreadyFinished>());
      expect(apply(t, load(1, 0, 4)), isA<TrackIgnored>());
    });

    test('missing loads: FINISH waits for a resend', () {
      final t = HarvestSessionTracker();
      apply(t, load(2, 1, 3));
      const finish = FinishMessage(sessionId: 's1', seq: 3, loadCount: 2);
      final r = apply(t, finish) as TrackSessionIncomplete;
      expect(r.missing, 1);
      apply(t, load(1, 0, 2));
      expect(apply(t, finish), isA<TrackSessionComplete>());
    });

    test('sessions finished before a restart stay finished', () {
      final t = HarvestSessionTracker(finishedSessionIds: ['s1']);
      expect(
        apply(t, const FinishMessage(sessionId: 's1', seq: 1, loadCount: 0)),
        isA<TrackAlreadyFinished>(),
      );
    });
  });

  group('cart controller with the test cart', () {
    late _FakeHarvests harvests;
    late MemorySessionStore store;
    late MockCartDevice device;
    late CartConnectionController cart;
    late SessionController session;

    Future<void> settle() => pumpEventQueue();

    Future<void> setUpController() async {
      final clock = AppClock();
      session = SessionController(_FakeAuth(_farmer()), clock);
      await settle();
      device = MockCartDevice(now: clock.now);
      cart = CartConnectionController(
        link: MockCartLink(device, latency: Duration.zero),
        harvests: harvests,
        clock: clock,
        session: session,
        store: store,
      );
      await settle();
    }

    setUp(() async {
      harvests = _FakeHarvests();
      store = MemorySessionStore();
      await setUpController();
    });

    test('products are sent, one label per session, ACK clears SD', () async {
      expect(await cart.connect(_cart, ownCartId: _cart), isTrue);
      await settle();
      expect(device.products, _products);

      device.pressProduct(0);
      device.addKg(4);
      device.pressProduct(1); // closes tomato: 4 kg
      device.addKg(1.5);
      await settle();
      expect(cart.currentLoads.single.productName, 'طماطم');

      device.pressFinish(); // closes pepper: 1.5 kg
      device.pressFinish(); // repeated FINISH
      await settle();

      expect(harvests.calls, hasLength(1));
      final call = harvests.calls.single;
      expect(call.records.map((r) => r.productName), ['طماطم', 'فلفل']);
      expect(call.records.map((r) => r.quantity), [4, 1.5]);
      expect(cart.pendingSessions, isEmpty);
      expect(cart.notice?.kind, CartNoticeKind.published);
      expect(device.storedSessions, 0); // ACK received
    });

    test('harvest while out of range is replayed and published', () async {
      await cart.connect(_cart, ownCartId: _cart);
      await settle();
      device.setInRange(false);
      await settle();
      expect(cart.isConnected, isFalse);

      device.pressProduct(2);
      device.addKg(5);
      device.pressFinish();
      expect(device.storedSessions, 1);
      expect(harvests.calls, isEmpty);

      device.setInRange(true);
      await cart.connect(_cart, ownCartId: _cart);
      await settle();
      expect(harvests.calls.single.records.single.productName, 'بصل');
      expect(device.storedSessions, 0);
    });

    test('no network: kept on the phone, published on retry', () async {
      harvests.failing = true;
      await cart.connect(_cart, ownCartId: _cart);
      await settle();
      device.pressProduct(0);
      device.addKg(1);
      device.pressFinish();
      await settle();

      expect(cart.pendingSessions, hasLength(1));
      expect(cart.notice?.kind, CartNoticeKind.waitingForNetwork);
      expect(device.storedSessions, 1); // not acknowledged: still on SD
      expect((await store.load('farmer-1')).pending, hasLength(1));

      harvests.failing = false;
      await cart.retryNow();
      await settle();
      expect(cart.pendingSessions, isEmpty);
      expect(harvests.calls, hasLength(1));
      expect(device.storedSessions, 0);
    });

    test('pending sessions survive an app restart', () async {
      harvests.failing = true;
      await cart.connect(_cart, ownCartId: _cart);
      await settle();
      device.pressProduct(1);
      device.addKg(2);
      device.pressFinish();
      await settle();
      cart.dispose();

      harvests.failing = false;
      await setUpController(); // same store = same phone storage
      await settle();
      expect(harvests.calls, hasLength(1));
      expect(cart.pendingSessions, isEmpty);
    });

    test('FINISH without any load publishes nothing', () async {
      await cart.connect(_cart, ownCartId: _cart);
      await settle();
      device.pressProduct(0);
      device.pressFinish();
      await settle();
      expect(harvests.calls, isEmpty);
      expect(cart.notice?.kind, CartNoticeKind.emptySession);
    });

    test('Bluetooth off: no scan, then usable when turned on', () async {
      final link = _RadioLink();
      final c = CartConnectionController(
        link: link,
        harvests: harvests,
        clock: AppClock(),
        session: session,
        store: store,
      );
      link.radio.add(false);
      await settle();
      expect(c.status, CartLinkStatus.bluetoothOff);
      await c.scan(ownCartId: _cart);
      expect(link.scans, 0);

      link.radio.add(true);
      await settle();
      expect(c.status, CartLinkStatus.disconnected);
      await c.scan(ownCartId: _cart);
      expect(link.scans, 1);
      expect(c.notice?.kind, CartNoticeKind.scanFailed); // permission refused
      expect(c.notice?.detail, 'permission denied');
      c.dispose();
    });

    test('another cart cannot be connected', () async {
      expect(await cart.connect('NESMA-CART-0999', ownCartId: _cart), isFalse);
    });
  });
}

AppUser _farmer() => AppUser(
  uid: 'farmer-1',
  role: UserRole.farmer,
  email: 'f@test.tn',
  firstName: 'سلمى',
  lastName: 'بن علي',
  phoneNumber: '+216 22 333 444',
  address: 'سيدي بوزيد',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  selectedProducts: _products,
  cartId: _cart,
);

class _FakeAuth implements AuthRepository {
  _FakeAuth(this.user);
  final AppUser user;

  @override
  Stream<AppUser?> userChanges() => Stream.value(user);

  @override
  Future<Duration?> measureServerClockOffset() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A link whose Bluetooth can be switched off and whose scan is refused.
class _RadioLink implements CartLink {
  final radio = StreamController<bool>.broadcast();
  int scans = 0;

  @override
  Stream<bool> get bluetoothEnabled => radio.stream;

  @override
  Future<List<DiscoveredCart>> scan() async {
    scans++;
    throw const CartLinkException('permission denied');
  }

  @override
  Stream<String> get incoming => const Stream.empty();

  @override
  Stream<void> get connectionLost => const Stream.empty();

  @override
  bool get isConnected => false;

  @override
  Future<void> disconnect() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Call {
  _Call(this.sessionId, this.records);
  final String sessionId;
  final List<HarvestRecord> records;
}

/// Records publications; a session published twice counts once, like the
/// deterministic label ID in Firestore.
class _FakeHarvests implements HarvestRepository {
  final calls = <_Call>[];
  bool failing = false;

  @override
  Future<PublishOutcome> publishSession({
    required AppUser farmer,
    required String sessionId,
    required List<HarvestRecord> records,
    required DateTime serverNow,
  }) async {
    if (failing) throw TimeoutException('offline');
    if (calls.any((c) => c.sessionId == sessionId)) {
      return PublishOutcome.alreadyPublished;
    }
    calls.add(_Call(sessionId, records));
    return PublishOutcome.published;
  }

  @override
  Stream<List<HarvestRecord>> watchFarmerHarvests(String farmerId) =>
      const Stream.empty();
  @override
  Stream<List<HarvestLabel>> watchFarmerLabels(String farmerId) =>
      const Stream.empty();
  @override
  Stream<List<HarvestLabel>> watchCatalogueLabels({
    required DateTime activeAfter,
  }) => const Stream.empty();
  @override
  Future<int> deleteExpiredLabels({
    required String farmerId,
    required DateTime now,
  }) async => 0;
}
