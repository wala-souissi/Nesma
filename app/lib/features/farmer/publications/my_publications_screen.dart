import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../models/harvest_label.dart';
import '../../../services/app_clock.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';

/// "منشوراتي": the farmer's labels that have not expired yet.
class MyPublicationsScreen extends StatelessWidget {
  const MyPublicationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final labels = context.watch<List<HarvestLabel>?>();
    final now = context.watch<AppClock>().now();
    if (labels == null) return const LoadingView();

    final active = labels.where((l) => l.isActiveAt(now)).toList()
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));

    return PageBody(
      title: AppStrings.myPubsTitle,
      children: [
        if (active.isEmpty)
          const EmptyState(AppStrings.noPubs, emoji: '📢')
        else
          NesmaCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: DividedColumn(
              children: [for (final l in active) _LabelRow(label: l, now: now)],
            ),
          ),
      ],
    );
  }
}

class _LabelRow extends StatelessWidget {
  const _LabelRow({required this.label, required this.now});
  final HarvestLabel label;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return InkWell(
      onTap: () => showLabelDetails(context, label, now),
      child: Row(
        children: [
          ProductThumb(label.productNames.first),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.productNames.join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  AppStrings.collectedOn(
                    Fmt.day(label.harvestedAt, withYear: true),
                  ),
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Fmt.kg(label.totalQuantity),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              ExpiryBadge(remaining: label.remainingAt(now)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet with every field of a label.
void showLabelDetails(BuildContext context, HarvestLabel label, DateTime now) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final p = context.nesma;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(AppStrings.labelDetails),
              for (final item in label.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      ProductThumb(item.productName, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.productName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        Fmt.kg(item.quantity),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              Divider(color: p.border),
              KeyValueList(
                entries: [
                  (AppStrings.labelId, LtrText(label.id)),
                  (
                    AppStrings.harvestedAt,
                    Text(Fmt.dateTime(label.harvestedAt)),
                  ),
                  (
                    AppStrings.publishedAt,
                    Text(Fmt.dateTime(label.publishedAt)),
                  ),
                  (AppStrings.expiresAt, Text(Fmt.dateTime(label.expiresAt))),
                  (AppStrings.cartId, LtrText(label.cartId)),
                  (
                    AppStrings.status,
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Wrap(
                        spacing: 8,
                        children: [
                          Text(
                            label.isActiveAt(now)
                                ? AppStrings.statusActive
                                : AppStrings.statusExpired,
                          ),
                          ExpiryBadge(remaining: label.remainingAt(now)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
