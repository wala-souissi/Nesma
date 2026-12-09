import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../l10n/app_strings.dart';
import '../constants/label_rules.dart';
import '../constants/product_catalog.dart';
import 'nesma_widgets.dart';

/// Searchable grid to pick exactly three seasonal products. The order of
/// selection is the order of the physical buttons (1, 2, 3).
class ProductPicker extends StatefulWidget {
  const ProductPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<ProductPicker> {
  String _query = '';

  void _toggle(String name) {
    final next = List.of(widget.selected);
    if (next.contains(name)) {
      next.remove(name);
    } else if (next.length >= LabelRules.productButtonCount) {
      showMessage(context, AppStrings.maxThreeProducts);
      return;
    } else {
      next.add(name);
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final q = _query.trim();
    final visible = ProductCatalog.all
        .where((x) => q.isEmpty || x.name.contains(q))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ButtonMappingTable(products: widget.selected),
        const SizedBox(height: 14),
        TextField(
          decoration: const InputDecoration(hintText: AppStrings.searchProduct),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final cols = (c.maxWidth / 100).floor().clamp(3, 6);
            const gap = 10.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final product in visible)
                  SizedBox(
                    width: w,
                    child: _ProductTile(
                      info: product,
                      order: widget.selected.indexOf(product.name),
                      onTap: () => _toggle(product.name),
                    ),
                  ),
              ],
            );
          },
        ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              '—',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted),
            ),
          ),
      ],
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.info,
    required this.order,
    required this.onTap,
  });

  final ProductInfo info;

  /// -1 when not selected, otherwise the button index (0..2).
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final selected = order >= 0;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? p.greenPale : p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? p.greenSecondary : p.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Stack(
            // Centre the emoji + name in the tile (default is top-start).
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 6,
                ),
                child: Column(
                  children: [
                    ProductThumb(info.name, size: 46),
                    const SizedBox(height: 6),
                    Text(
                      info.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              if (selected)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: p.green,
                    child: Text(
                      '${order + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Button 1 → Pepper" table shown during configuration and in the profile.
class ButtonMappingTable extends StatelessWidget {
  const ButtonMappingTable({super.key, required this.products});
  final List<String> products;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return NesmaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: DividedColumn(
        children: [
          for (var i = 0; i < LabelRules.productButtonCount; i++)
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.green,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '🔘 ${AppStrings.button(i + 1)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // arrow_forward is mirrored in RTL, so it points from the
                // button towards the product name.
                Icon(Icons.arrow_forward, size: 16, color: p.muted),
                const SizedBox(width: 10),
                if (i < products.length) ...[
                  ProductThumb(products[i], size: 32),
                  const SizedBox(width: 8),
                  Text(
                    products[i],
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ] else
                  Text('—', style: TextStyle(color: p.muted)),
              ],
            ),
        ],
      ),
    );
  }
}
