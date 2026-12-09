import 'package:material_ui/material_ui.dart';

import '../shared/constants/label_rules.dart';

/// One weighed load in the farmer's private history (Firestore `harvests`).
///
/// [productName] is copied at harvest time, so changing the seasonal products
/// later never rewrites old records.
@immutable
class HarvestRecord {
  const HarvestRecord({
    required this.id,
    required this.farmerId,
    required this.productName,
    required this.quantity,
    this.unit = LabelRules.defaultUnit,
    required this.harvestedAt,
    required this.cartId,
    required this.sessionId,
    this.isSynced = true,
  });

  final String id;
  final String farmerId;
  final String productName;
  final double quantity;
  final String unit;

  /// Cart RTC time when available.
  final DateTime harvestedAt;
  final String cartId;
  final String sessionId;

  /// False while the record only exists on the phone or on the cart's SD
  /// card and has not reached the server yet.
  final bool isSynced;
}
