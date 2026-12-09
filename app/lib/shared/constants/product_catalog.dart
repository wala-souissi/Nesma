import 'package:material_ui/material_ui.dart';

/// Visual information for a vegetable or fruit (emoji illustration + tile
/// colour). This is only the list the farmer *chooses from*: which three
/// products are on her cart buttons always comes from her profile.
@immutable
class ProductInfo {
  const ProductInfo(this.name, this.emoji, this.color);

  final String name;
  final String emoji;
  final Color color;
}

abstract final class ProductCatalog {
  /// The first eight entries use the exact emoji and colours of the design
  /// reference.
  static const List<ProductInfo> all = [
    ProductInfo('بطاطا', '🥔', Color(0xFFE9D6A8)),
    ProductInfo('طماطم', '🍅', Color(0xFFF6B8A8)),
    ProductInfo('فلفل', '🌶️', Color(0xFFC6E3B2)),
    ProductInfo('برتقال', '🍊', Color(0xFFFBD79A)),
    ProductInfo('تمر', '🌴', Color(0xFFE5C590)),
    ProductInfo('بصل', '🧅', Color(0xFFE8D2E6)),
    ProductInfo('زيتون', '🫒', Color(0xFFD3E3A6)),
    ProductInfo('بطيخ', '🍉', Color(0xFFF3B9C0)),
    ProductInfo('فراولة', '🍓', Color(0xFFF7C1C8)),
    ProductInfo('تفاح', '🍎', Color(0xFFF6C0B0)),
    ProductInfo('عنب', '🍇', Color(0xFFDCCBE8)),
    ProductInfo('ليمون', '🍋', Color(0xFFF7EC9C)),
    ProductInfo('جزر', '🥕', Color(0xFFF9CFA0)),
    ProductInfo('خيار', '🥒', Color(0xFFCFE6B8)),
    ProductInfo('باذنجان', '🍆', Color(0xFFDCC9E6)),
    ProductInfo('ثوم', '🧄', Color(0xFFEEE6D6)),
    ProductInfo('خس', '🥬', Color(0xFFD2ECC4)),
    ProductInfo('خوخ', '🍑', Color(0xFFFBD2A8)),
    ProductInfo('إجاص', '🍐', Color(0xFFDDEBB0)),
    ProductInfo('فول', '🫛', Color(0xFFCDE5BF)),
  ];

  static const ProductInfo _fallbackStyle = ProductInfo(
    '',
    '🧺',
    Color(0xFFE2F1DB),
  );

  /// Looks up the visual for any product name. Unknown names (for example a
  /// product saved before the catalogue changed) still get a basket icon.
  static ProductInfo of(String name) {
    for (final p in all) {
      if (p.name == name) return p;
    }
    return ProductInfo(name, _fallbackStyle.emoji, _fallbackStyle.color);
  }
}
