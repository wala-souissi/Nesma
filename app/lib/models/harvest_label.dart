import 'package:material_ui/material_ui.dart';

import '../shared/constants/label_rules.dart';

/// One product line inside a label.
@immutable
class LabelItem {
  const LabelItem({
    required this.productName,
    required this.quantity,
    this.unit = LabelRules.defaultUnit,
  });

  final String productName;
  final double quantity;
  final String unit;
}

/// A published harvest label (Firestore `labels`). It is public and visible
/// in the buyer catalogue until [expiresAt].
///
/// The farmer's name, phone and address are copied at publication time so
/// the label stays exactly as published.
@immutable
class HarvestLabel {
  const HarvestLabel({
    required this.id,
    required this.farmerId,
    required this.farmerName,
    required this.farmerPhone,
    required this.farmerAddress,
    required this.items,
    required this.harvestedAt,
    required this.publishedAt,
    required this.expiresAt,
    required this.cartId,
    required this.sessionId,
  });

  final String id;
  final String farmerId;
  final String farmerName;
  final String farmerPhone;
  final String farmerAddress;
  final List<LabelItem> items;

  /// When the harvest session took place (cart RTC).
  final DateTime harvestedAt;

  /// Server timestamp of publication.
  final DateTime publishedAt;

  /// Always [publishedAt] + [LabelRules.validity].
  final DateTime expiresAt;
  final String cartId;
  final String sessionId;

  double get totalQuantity => items.fold(0, (s, i) => s + i.quantity);

  List<String> get productNames => [for (final i in items) i.productName];

  bool isActiveAt(DateTime now) => now.isBefore(expiresAt);

  Duration remainingAt(DateTime now) {
    final d = expiresAt.difference(now);
    return d.isNegative ? Duration.zero : d;
  }

  /// The region is the last part of the address ("طريق قربة، نابل" → "نابل").
  String get region => regionOf(farmerAddress);

  static String regionOf(String address) {
    final parts = address.split(RegExp('[،,]'));
    return parts.last.trim();
  }
}
