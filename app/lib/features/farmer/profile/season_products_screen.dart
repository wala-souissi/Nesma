import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/constants/label_rules.dart';
import '../../../shared/widgets/nesma_header.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../../shared/widgets/product_picker.dart';
import '../../authentication/session_controller.dart';

/// Change the three seasonal products. Only the profile changes; past
/// harvests and labels keep the names they were recorded with.
class SeasonProductsScreen extends StatefulWidget {
  const SeasonProductsScreen({super.key});

  @override
  State<SeasonProductsScreen> createState() => _SeasonProductsScreenState();
}

class _SeasonProductsScreenState extends State<SeasonProductsScreen> {
  late List<String> _products;
  late final List<String> _initial;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initial = List.of(
      context.read<SessionController>().user?.selectedProducts ?? const [],
    );
    _products = List.of(_initial);
  }

  Future<void> _save() async {
    if (_products.length != LabelRules.productButtonCount) {
      showMessage(context, AppStrings.needThreeProducts);
      return;
    }
    setState(() => _busy = true);
    final session = context.read<SessionController>();
    final navigator = Navigator.of(context);
    try {
      // The cart controller sees the new products and sends them to the
      // cart (now if connected, otherwise at the next connection).
      await session.updateSeasonProducts(_products);
      if (mounted) showMessage(context, AppStrings.saved);
      navigator.pop();
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unchanged = listEquals(_products, _initial);
    return Scaffold(
      appBar: const NesmaHeader(showBack: true),
      body: PageBody(
        title: AppStrings.seasonTitle,
        subtitle: AppStrings.seasonBody,
        children: [
          ProductPicker(
            selected: _products,
            onChanged: (v) => setState(() => _products = v),
          ),
          const SizedBox(height: 80),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: context.nesma.card,
          border: Border(top: BorderSide(color: context.nesma.border)),
        ),
        child: SafeArea(
          top: false,
          child: PrimaryButton(
            label: AppStrings.save,
            loading: _busy,
            onPressed: unchanged ? null : _save,
          ),
        ),
      ),
    );
  }
}
