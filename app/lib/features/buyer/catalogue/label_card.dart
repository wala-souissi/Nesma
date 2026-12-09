import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../models/harvest_label.dart';
import '../../../services/phone_launcher.dart';
import '../../../shared/constants/product_catalog.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';

/// Product card of the catalogue (`.card.pc` in the reference): coloured
/// image band with the remaining-time badge, farmer, products, date,
/// address, phone and the call button.
class LabelCard extends StatelessWidget {
  const LabelCard({super.key, required this.label, required this.now});

  final HarvestLabel label;
  final DateTime now;

  Future<void> _call(BuildContext context) async {
    final ok = await PhoneLauncher.dial(label.farmerPhone);
    if (!ok && context.mounted) showMessage(context, AppStrings.callFailed);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final first = ProductCatalog.of(label.productNames.first);
    final muted = TextStyle(color: p.muted, fontSize: 14);

    return NesmaCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 110,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [first.color, p.greenPale],
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Text(
                    label.productNames
                        .map((n) => ProductCatalog.of(n).emoji)
                        .take(3)
                        .join(' '),
                    style: const TextStyle(fontSize: 50),
                  ),
                ),
                PositionedDirectional(
                  top: 10,
                  end: 10,
                  child: ExpiryBadge(remaining: label.remainingAt(now)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.farmerName,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: p.heading,
                  ),
                ),
                const SizedBox(height: 4),
                for (final item in label.items)
                  _Line(
                    child: Text(
                      '${item.productName} · ${Fmt.kg(item.quantity)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                _Line(
                  child: Text(
                    '📅 ${AppStrings.collectedOn(Fmt.day(label.harvestedAt, withYear: true))}',
                    style: muted,
                  ),
                ),
                _Line(child: Text('📍 ${label.farmerAddress}', style: muted)),
                _Line(
                  child: Row(
                    children: [
                      Text('📞 ', style: muted),
                      LtrText(label.farmerPhone, style: muted),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => _call(context),
                    child: const Text(AppStrings.callFarmer),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: child);
}
