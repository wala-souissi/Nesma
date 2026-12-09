import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../models/harvest_record.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';

/// "الصابة اليومية": the farmer's private harvest records grouped by day.
/// History is kept even after the public label has expired.
class DailyHarvestScreen extends StatelessWidget {
  const DailyHarvestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final harvests = context.watch<List<HarvestRecord>?>();
    if (harvests == null) return const LoadingView();

    final byDay = <DateTime, List<HarvestRecord>>{};
    for (final h in harvests) {
      byDay.putIfAbsent(dayStart(h.harvestedAt), () => []).add(h);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

    return PageBody(
      title: AppStrings.dailyTitle,
      children: [
        if (days.isEmpty) const EmptyState(AppStrings.noHarvest),
        for (final day in days) ...[
          _DayCard(day: day, records: byDay[day]!),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.records});
  final DateTime day;
  final List<HarvestRecord> records;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final total = records.fold<double>(0, (s, h) => s + h.quantity);
    final sorted = [...records]
      ..sort((a, b) => b.harvestedAt.compareTo(a.harvestedAt));
    return NesmaCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '🗓️ ${Fmt.day(day, withYear: true)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                AppStrings.dayTotal(Fmt.kg(total)),
                style: TextStyle(color: p.muted, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 4),
          DividedColumn(
            children: [
              for (final h in sorted)
                Row(
                  children: [
                    ProductThumb(h.productName),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(h.productName),
                          Row(
                            children: [
                              Text(
                                '🕒 ${Fmt.time(h.harvestedAt)}',
                                style: TextStyle(color: p.muted, fontSize: 13),
                              ),
                              if (!h.isSynced) ...[
                                const SizedBox(width: 8),
                                const StatusBadge(
                                  AppStrings.notSynced,
                                  tone: BadgeTone.soon,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Text(
                      Fmt.kg(h.quantity),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
