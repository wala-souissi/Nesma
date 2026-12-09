import 'dart:async';

import '../../models/app_user.dart';
import '../auth_repository.dart';
import 'demo_store.dart';

/// Demo-mode authentication working on [DemoStore]. Same contract as the
/// Firebase implementation, so the screens do not know the difference.
class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository(this._store);

  final DemoStore _store;
  final _session = StreamController<AppUser?>.broadcast();
  String? _uid;

  AppUser? get _current => _uid == null ? null : _store.users[_uid];

  void _emit() => _session.add(_current);

  @override
  Stream<AppUser?> userChanges() async* {
    yield _current;
    yield* _session.stream;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final key = email.trim().toLowerCase();
    if (_store.passwords[key] != password) {
      throw const AuthFailure('الإيميل ولا كلمة السر موش صحاح');
    }
    _uid = _store.users.values.firstWhere((u) => u.email == key).uid;
    _emit();
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    String firstName = '',
    String lastName = '',
    String phoneNumber = '',
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final key = email.trim().toLowerCase();
    if (_store.passwords.containsKey(key)) {
      throw const AuthFailure('فما حساب بالإيميل هذا');
    }
    final now = DateTime.now();
    final user = AppUser(
      uid: 'demo-user-${now.microsecondsSinceEpoch}',
      role: role,
      email: key,
      firstName: firstName,
      lastName: lastName,
      phoneNumber: phoneNumber,
      createdAt: now,
      updatedAt: now,
    );
    _store.users[user.uid] = user;
    _store.passwords[key] = password;
    _uid = user.uid;
    _emit();
  }

  @override
  Future<void> signOut() async {
    _uid = null;
    _emit();
  }

  @override
  Future<void> saveProfile(AppUser user) async {
    if (user.uid != _uid) throw const AuthFailure('ما عندكش الحق');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final cartId = user.cartId;
    if (cartId != null) {
      _store.carts.updateAll((id, owner) => owner == user.uid ? null : owner);
      _store.carts[cartId] = user.uid;
    }
    _store.users[user.uid] = user.copyWith(updatedAt: DateTime.now());
    _store.notifyChanged();
    _emit();
  }

  /// Demo mode has no server: the phone clock is used.
  @override
  Future<Duration?> measureServerClockOffset() async => null;

  @override
  Future<void> verifyCartAvailable(String cartId) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!_store.carts.containsKey(cartId)) {
      throw const AuthFailure('رقم الشاريو هذا موش مسجّل. ثبّتي في الرقم.');
    }
    final owner = _store.carts[cartId];
    if (owner != null && owner != _uid) {
      throw const AuthFailure('الشاريو هذا مربوط بفلاحة أخرى.');
    }
  }
}
