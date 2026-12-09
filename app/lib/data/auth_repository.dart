import '../models/app_user.dart';

/// Error with a message that can be shown to the user as-is.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Authentication + the signed-in user's own profile.
///
/// Implemented by `DemoAuthRepository` (Stage 1) and by a Firebase
/// Authentication + Firestore `users` implementation (Stage 2).
abstract interface class AuthRepository {
  /// Emits the signed-in user's profile, or null when signed out.
  Stream<AppUser?> userChanges();

  Future<void> signIn({required String email, required String password});

  /// Creates the account and an initial `users/{uid}` profile.
  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    String firstName,
    String lastName,
    String phoneNumber,
  });

  Future<void> signOut();

  /// Saves the signed-in user's profile (a user can only write her own).
  Future<void> saveProfile(AppUser user);

  /// Checks that [cartId] exists in the `carts` registry and is free or
  /// already linked to this farmer. Throws [AuthFailure] otherwise.
  Future<void> verifyCartAvailable(String cartId);

  /// Server time minus phone time, so expiry never depends on a wrong phone
  /// clock. Null when it cannot be measured (offline, demo mode).
  Future<Duration?> measureServerClockOffset();
}
