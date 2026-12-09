import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../models/app_user.dart';
import '../../services/app_clock.dart';

/// Holds the signed-in user and exposes the account actions to the screens.
class SessionController extends ChangeNotifier {
  SessionController(this._auth, this._clock) {
    _sub = _auth.userChanges().listen(
      (u) {
        final newUid = u?.uid;
        _user = u;
        _ready = true;
        notifyListeners();
        if (newUid != null && newUid != _clockSyncedFor) {
          _clockSyncedFor = newUid;
          _syncServerClock();
        }
        if (newUid == null) _clockSyncedFor = null;
      },
      onError: (Object e) {
        // e.g. profile unreadable: behave as signed out instead of hanging.
        _user = null;
        _ready = true;
        notifyListeners();
      },
    );
  }

  final AuthRepository _auth;
  final AppClock _clock;
  late final StreamSubscription<AppUser?> _sub;

  AppUser? _user;
  bool _ready = false;
  String? _clockSyncedFor;

  /// Labels expire on server time: measure how far the phone clock is off.
  Future<void> _syncServerClock() async {
    final offset = await _auth.measureServerClockOffset();
    if (offset != null) _clock.setServerOffset(offset);
  }

  AppUser? get user => _user;

  /// False until the first auth state is known (shows the splash screen).
  bool get ready => _ready;

  Future<void> signIn(String email, String password) =>
      _auth.signIn(email: email, password: password);

  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    String firstName = '',
    String lastName = '',
    String phoneNumber = '',
  }) => _auth.register(
    email: email,
    password: password,
    role: role,
    firstName: firstName,
    lastName: lastName,
    phoneNumber: phoneNumber,
  );

  Future<void> signOut() => _auth.signOut();

  Future<void> verifyCart(String cartId) => _auth.verifyCartAvailable(cartId);

  Future<void> updateProfile({
    required String firstName,
    required String lastName,
    required String phoneNumber,
    required String address,
  }) {
    final u = _requireUser();
    return _auth.saveProfile(
      u.copyWith(
        firstName: firstName,
        lastName: lastName,
        phoneNumber: phoneNumber,
        address: address,
      ),
    );
  }

  /// Saves the whole farmer configuration at the end of onboarding.
  Future<void> completeFarmerSetup({
    required String firstName,
    required String lastName,
    required String phoneNumber,
    required String address,
    required List<String> products,
    required String cartId,
  }) {
    final u = _requireUser();
    return _auth.saveProfile(
      u.copyWith(
        firstName: firstName,
        lastName: lastName,
        phoneNumber: phoneNumber,
        address: address,
        selectedProducts: List.unmodifiable(products),
        cartId: cartId,
        configurationUpdatedAt: DateTime.now(),
      ),
    );
  }

  /// New season: only the profile changes. Old harvest records and labels
  /// keep the product names they were saved with.
  Future<void> updateSeasonProducts(List<String> products) {
    final u = _requireUser();
    return _auth.saveProfile(
      u.copyWith(
        selectedProducts: List.unmodifiable(products),
        configurationUpdatedAt: DateTime.now(),
      ),
    );
  }

  AppUser _requireUser() {
    final u = _user;
    if (u == null) throw const AuthFailure('لازمك تدخل للحساب');
    return u;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
