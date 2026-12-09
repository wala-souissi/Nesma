import 'package:material_ui/material_ui.dart';

import '../../../models/harvest_label.dart';

/// Search + filters of the catalogue, as pure logic (unit-testable).
@immutable
class CatalogueFilter {
  const CatalogueFilter({this.query = '', this.productType, this.region});

  /// Matches a product name or the farmer's name.
  final String query;

  /// null = "كل الأنواع".
  final String? productType;

  /// null = "كل الجهات".
  final String? region;

  CatalogueFilter copyWith({
    String? query,
    String? Function()? productType,
    String? Function()? region,
  }) {
    return CatalogueFilter(
      query: query ?? this.query,
      productType: productType != null ? productType() : this.productType,
      region: region != null ? region() : this.region,
    );
  }

  /// Active labels matching the filter, newest first.
  List<HarvestLabel> apply(List<HarvestLabel> labels, DateTime now) {
    final q = _normalize(query);
    final result = labels.where((l) {
      if (!l.isActiveAt(now)) return false;
      if (productType != null && !l.productNames.contains(productType)) {
        return false;
      }
      if (region != null && l.region != region) return false;
      if (q.isEmpty) return true;
      return _normalize(l.farmerName).contains(q) ||
          l.productNames.any((p) => _normalize(p).contains(q));
    }).toList()..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    return result;
  }

  /// Product types and regions present in the active labels (the filter
  /// options come from real data, nothing is hardcoded).
  static (List<String>, List<String>) options(
    List<HarvestLabel> labels,
    DateTime now,
  ) {
    final types = <String>{};
    final regions = <String>{};
    for (final l in labels.where((l) => l.isActiveAt(now))) {
      types.addAll(l.productNames);
      regions.add(l.region);
    }
    return (types.toList()..sort(), regions.toList()..sort());
  }

  /// Arabic-friendly comparison: ignores spaces at the ends, tatweel and the
  /// different forms of alef / ta marbuta / alef maqsura.
  static String _normalize(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll('ـ', '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');
}
