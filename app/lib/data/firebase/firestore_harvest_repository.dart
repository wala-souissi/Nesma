import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/app_user.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';
import '../../shared/constants/label_rules.dart';
import '../harvest_repository.dart';
import 'firebase_errors.dart';
import 'firestore_mappers.dart';

/// Harvest history (`harvests`) and published labels (`labels`) in Firestore.
class FirestoreHarvestRepository implements HarvestRepository {
  FirestoreHarvestRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Upper bound per query, enough for a season of history on a phone.
  static const _historyLimit = 500;

  CollectionReference<Map<String, dynamic>> get _harvests =>
      _db.collection(Col.harvests);
  CollectionReference<Map<String, dynamic>> get _labels =>
      _db.collection(Col.labels);

  @override
  Stream<List<HarvestRecord>> watchFarmerHarvests(String farmerId) => _harvests
      .where('farmerId', isEqualTo: farmerId)
      .orderBy('harvestedAt', descending: true)
      .limit(_historyLimit)
      // Metadata changes update the "not synced yet" badge when the server
      // confirms a write made offline.
      .snapshots(includeMetadataChanges: true)
      .map((s) => s.docs.map(HarvestMapper.fromDoc).toList());

  @override
  Stream<List<HarvestLabel>> watchFarmerLabels(String farmerId) => _labels
      .where('farmerId', isEqualTo: farmerId)
      .orderBy('publishedAt', descending: true)
      .limit(_historyLimit)
      .snapshots()
      .map((s) => s.docs.map(LabelMapper.fromDoc).toList());

  @override
  Stream<List<HarvestLabel>> watchCatalogueLabels({
    required DateTime activeAfter,
  }) => _labels
      .where('expiresAt', isGreaterThan: Timestamp.fromDate(activeAfter))
      .orderBy('expiresAt', descending: true)
      .limit(_historyLimit)
      .snapshots()
      .map((s) => s.docs.map(LabelMapper.fromDoc).toList());

  @override
  Future<int> deleteExpiredLabels({
    required String farmerId,
    required DateTime now,
  }) async {
    final expired = await _labels
        .where('farmerId', isEqualTo: farmerId)
        .where('expiresAt', isLessThanOrEqualTo: Timestamp.fromDate(now))
        .limit(100)
        .get(const GetOptions(source: Source.server));
    var deleted = 0;
    for (final doc in expired.docs) {
      try {
        await doc.reference.delete();
        deleted++;
      } on FirebaseException {
        // Not expired yet by server time (phone clock ahead): skip it, it
        // will be deleted on a later cleanup.
      }
    }
    return deleted;
  }

  @override
  Future<PublishOutcome> publishSession({
    required AppUser farmer,
    required String sessionId,
    required List<HarvestRecord> records,
    required DateTime serverNow,
  }) async {
    if (records.isEmpty) {
      throw ArgumentError('A session needs at least one load');
    }
    final cartId = farmer.cartId!;

    // 1. Private history. Deterministic IDs: re-sending the same session
    //    rewrites identical documents instead of adding duplicates. These
    //    writes also work offline (queued by Firestore), so no load is lost.
    final batch = _db.batch();
    for (var i = 0; i < records.length; i++) {
      final id = DocIds.harvest(farmer.uid, sessionId, i);
      final r = records[i];
      batch.set(
        _harvests.doc(id),
        HarvestMapper.toMap(
          HarvestRecord(
            id: id,
            farmerId: farmer.uid,
            productName: r.productName,
            quantity: r.quantity,
            unit: r.unit,
            harvestedAt: r.harvestedAt,
            cartId: cartId,
            sessionId: sessionId,
          ),
        ),
      );
    }
    // Not awaited: completes when the server acknowledges (maybe later).
    batch.commit().ignore();

    // 2. Public label: created at most once per session. The transaction
    //    needs the network; if it fails the caller keeps the session pending
    //    and retries (Stage 3).
    final labelRef = _labels.doc(DocIds.label(farmer.uid, sessionId));
    final firstLoad = records
        .map((r) => r.harvestedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    try {
      return await _db.runTransaction((tx) async {
        final existing = await tx.get(labelRef);
        if (existing.exists) return PublishOutcome.alreadyPublished;
        tx.set(labelRef, {
          'labelId': labelRef.id,
          'farmerId': farmer.uid,
          'farmerName': farmer.fullName,
          'farmerPhone': farmer.phoneNumber,
          'farmerAddress': farmer.address,
          'products': [
            for (final item in labelItemsFor(records))
              {
                'productName': item.productName,
                'quantity': item.quantity,
                'unit': item.unit,
              },
          ],
          'harvestedAt': Timestamp.fromDate(firstLoad),
          // Publication time is decided by the server, not the phone.
          'publishedAt': FieldValue.serverTimestamp(),
          // The rules accept it only if it is publishedAt + 7 days (±10 min).
          'expiresAt': Timestamp.fromDate(serverNow.add(LabelRules.validity)),
          'cartId': cartId,
          'sessionId': sessionId,
        });
        return PublishOutcome.published;
      });
    } catch (e) {
      throw mapFirebaseError(e);
    }
  }
}
