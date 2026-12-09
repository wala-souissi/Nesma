import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/app_user.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';

/// Firestore <-> model conversion. Kept outside the models so they stay
/// independent of Firebase (and usable in demo mode and tests).
///
/// Collection and field names here must match `firestore.rules`.
abstract final class Col {
  static const users = 'users';
  static const harvests = 'harvests';
  static const labels = 'labels';
  static const carts = 'carts';
}

DateTime _date(Object? v, [DateTime? fallback]) => switch (v) {
  Timestamp t => t.toDate(),
  // A serverTimestamp() not yet confirmed by the server reads as null
  // in local snapshots: use "now" until the real value arrives.
  _ => fallback ?? DateTime.now(),
};

DateTime? _optDate(Object? v) => v is Timestamp ? v.toDate() : null;

double _num(Object? v) => v is num ? v.toDouble() : 0;

abstract final class UserMapper {
  static AppUser fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return AppUser(
      uid: doc.id,
      role: d['role'] == 'farmer' ? UserRole.farmer : UserRole.buyer,
      email: d['email'] as String? ?? '',
      firstName: d['firstName'] as String? ?? '',
      lastName: d['lastName'] as String? ?? '',
      phoneNumber: d['phoneNumber'] as String? ?? '',
      address: d['address'] as String? ?? '',
      createdAt: _date(d['createdAt']),
      updatedAt: _date(d['updatedAt']),
      selectedProducts: List<String>.from(
        d['selectedProducts'] as List? ?? const [],
      ),
      cartId: d['cartId'] as String?,
      configurationUpdatedAt: _optDate(d['configurationUpdatedAt']),
    );
  }

  /// Fields written when the account is created.
  static Map<String, Object?> forCreate(AppUser u) => {
    'uid': u.uid,
    'role': u.role.name,
    'email': u.email,
    'firstName': u.firstName,
    'lastName': u.lastName,
    'phoneNumber': u.phoneNumber,
    'address': u.address,
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
    if (u.isFarmer) ...{
      'selectedProducts': <String>[],
      'cartId': null,
      'configurationUpdatedAt': null,
    },
  };

  /// Editable fields (uid, role, email and createdAt never change).
  static Map<String, Object?> forUpdate(
    AppUser u, {
    required bool productsChanged,
  }) => {
    'firstName': u.firstName,
    'lastName': u.lastName,
    'phoneNumber': u.phoneNumber,
    'address': u.address,
    'updatedAt': FieldValue.serverTimestamp(),
    if (u.isFarmer) ...{
      'selectedProducts': u.selectedProducts,
      'cartId': u.cartId,
      if (productsChanged)
        'configurationUpdatedAt': FieldValue.serverTimestamp(),
    },
  };
}

abstract final class HarvestMapper {
  static HarvestRecord fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return HarvestRecord(
      id: doc.id,
      farmerId: d['farmerId'] as String? ?? '',
      productName: d['productName'] as String? ?? '',
      quantity: _num(d['quantity']),
      unit: d['unit'] as String? ?? 'kg',
      harvestedAt: _date(d['harvestedAt']),
      cartId: d['cartId'] as String? ?? '',
      sessionId: d['sessionId'] as String? ?? '',
      // Written on the phone but not yet acknowledged by the server.
      isSynced: !doc.metadata.hasPendingWrites,
    );
  }

  static Map<String, Object?> toMap(HarvestRecord h) => {
    'harvestId': h.id,
    'farmerId': h.farmerId,
    'productName': h.productName,
    'quantity': h.quantity,
    'unit': h.unit,
    'harvestedAt': Timestamp.fromDate(h.harvestedAt),
    'cartId': h.cartId,
    'sessionId': h.sessionId,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

abstract final class LabelMapper {
  static HarvestLabel fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final publishedAt = _date(d['publishedAt']);
    return HarvestLabel(
      id: doc.id,
      farmerId: d['farmerId'] as String? ?? '',
      farmerName: d['farmerName'] as String? ?? '',
      farmerPhone: d['farmerPhone'] as String? ?? '',
      farmerAddress: d['farmerAddress'] as String? ?? '',
      items: [
        for (final raw in (d['products'] as List? ?? const []))
          if (raw is Map)
            LabelItem(
              productName: raw['productName'] as String? ?? '',
              quantity: _num(raw['quantity']),
              unit: raw['unit'] as String? ?? 'kg',
            ),
      ],
      harvestedAt: _date(d['harvestedAt'], publishedAt),
      publishedAt: publishedAt,
      expiresAt: _date(d['expiresAt']),
      cartId: d['cartId'] as String? ?? '',
      sessionId: d['sessionId'] as String? ?? '',
    );
  }
}
