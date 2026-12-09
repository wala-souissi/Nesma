/// Business rules for published harvest labels.
///
/// This is the single place the 7-day validity is defined in the app.
/// The Firestore rules and the TTL policy (Stage 2) enforce the same value
/// on the server.
abstract final class LabelRules {
  /// A label is visible for exactly seven days after publication.
  static const Duration validity = Duration(days: 7);

  /// Below this remaining time the badge turns amber ("soon").
  static const Duration expiringSoon = Duration(days: 2);

  /// Number of physical product buttons on the cart.
  static const int productButtonCount = 3;

  static const String defaultUnit = 'kg';
}
