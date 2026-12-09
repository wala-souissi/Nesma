import '../../models/app_user.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';
import '../../shared/constants/label_rules.dart';
import '../harvest_repository.dart';
import 'demo_store.dart';

class DemoHarvestRepository implements HarvestRepository {
  DemoHarvestRepository(this._store);

  final DemoStore _store;

  @override
  Stream<List<HarvestRecord>> watchFarmerHarvests(String farmerId) =>
      _store.watch(
        () => [
          for (final h in _store.harvests)
            if (h.farmerId == farmerId) h,
        ],
      );

  @override
  Stream<List<HarvestLabel>> watchFarmerLabels(String farmerId) => _store.watch(
    () => [
      for (final l in _store.labels)
        if (l.farmerId == farmerId) l,
    ],
  );

  /// Demo mode returns every label: the screens filter with the app clock,
  /// which the "⏩ نهار زايد" button moves forward.
  @override
  Stream<List<HarvestLabel>> watchCatalogueLabels({
    required DateTime activeAfter,
  }) => _store.watch(() => List.of(_store.labels));

  @override
  Future<int> deleteExpiredLabels({
    required String farmerId,
    required DateTime now,
  }) async {
    final before = _store.labels.length;
    _store.labels.removeWhere(
      (l) => l.farmerId == farmerId && !l.isActiveAt(now),
    );
    final deleted = before - _store.labels.length;
    if (deleted > 0) _store.notifyChanged();
    return deleted;
  }

  @override
  Future<PublishOutcome> publishSession({
    required AppUser farmer,
    required String sessionId,
    required List<HarvestRecord> records,
    required DateTime serverNow,
  }) async {
    final labelId = DocIds.label(farmer.uid, sessionId);
    if (_store.labels.any((l) => l.id == labelId)) {
      return PublishOutcome.alreadyPublished;
    }

    for (var i = 0; i < records.length; i++) {
      final id = DocIds.harvest(farmer.uid, sessionId, i);
      if (_store.harvests.any((h) => h.id == id)) continue;
      final r = records[i];
      _store.harvests.add(
        HarvestRecord(
          id: id,
          farmerId: farmer.uid,
          productName: r.productName,
          quantity: r.quantity,
          unit: r.unit,
          harvestedAt: r.harvestedAt,
          cartId: farmer.cartId ?? r.cartId,
          sessionId: sessionId,
        ),
      );
    }
    _store.harvests.sort((a, b) => b.harvestedAt.compareTo(a.harvestedAt));

    _store.labels.insert(
      0,
      HarvestLabel(
        id: labelId,
        farmerId: farmer.uid,
        farmerName: farmer.fullName,
        farmerPhone: farmer.phoneNumber,
        farmerAddress: farmer.address,
        items: labelItemsFor(records),
        harvestedAt: records
            .map((r) => r.harvestedAt)
            .reduce((a, b) => a.isBefore(b) ? a : b),
        publishedAt: serverNow,
        expiresAt: serverNow.add(LabelRules.validity),
        cartId: farmer.cartId ?? '',
        sessionId: sessionId,
      ),
    );
    _store.notifyChanged();
    return PublishOutcome.published;
  }
}
