import '../models/app_user.dart';
import '../models/harvest_label.dart';
import '../models/harvest_record.dart';

enum PublishOutcome {
  /// A new label was created.
  published,

  /// This session already has a label (FINISH received twice, or a resend
  /// after reconnecting): nothing was duplicated.
  alreadyPublished,
}

/// Harvest history and published labels.
///
/// Implemented by `DemoHarvestRepository` (demo mode) and
/// `FirestoreHarvestRepository` (Cloud Firestore).
abstract interface class HarvestRepository {
  /// The farmer's private harvest history, newest first.
  Stream<List<HarvestRecord>> watchFarmerHarvests(String farmerId);

  /// Labels published by one farmer, newest first (expired ones may be
  /// included until the server deletes them; screens filter with the clock).
  Stream<List<HarvestLabel>> watchFarmerLabels(String farmerId);

  /// Labels for the buyer catalogue that expire after [activeAfter].
  Stream<List<HarvestLabel>> watchCatalogueLabels({
    required DateTime activeAfter,
  });

  /// Permanently deletes this farmer's labels that expired before [now]
  /// (Spark plan cleanup, run when the farmer opens the app). The security
  /// rules only allow it once a label is expired by server time. Returns
  /// how many labels were deleted.
  Future<int> deleteExpiredLabels({
    required String farmerId,
    required DateTime now,
  });

  /// Saves the weighed loads of one cart session in the private history and
  /// publishes its label (all products of the session in one label).
  ///
  /// Idempotent per [sessionId]: calling it again never creates a second
  /// label or duplicates harvest records. [serverNow] comes from the
  /// server-corrected app clock.
  Future<PublishOutcome> publishSession({
    required AppUser farmer,
    required String sessionId,
    required List<HarvestRecord> records,
    required DateTime serverNow,
  });
}

/// Deterministic IDs make writes idempotent (same session → same documents).
abstract final class DocIds {
  static String label(String farmerId, String sessionId) =>
      '${farmerId}_$sessionId';

  static String harvest(String farmerId, String sessionId, int index) =>
      '${farmerId}_${sessionId}_$index';
}

/// Sums the session's loads per product, keeping the order of first use.
List<LabelItem> labelItemsFor(List<HarvestRecord> records) {
  final totals = <String, double>{};
  for (final r in records) {
    totals[r.productName] = (totals[r.productName] ?? 0) + r.quantity;
  }
  return [
    for (final e in totals.entries)
      LabelItem(productName: e.key, quantity: e.value),
  ];
}
