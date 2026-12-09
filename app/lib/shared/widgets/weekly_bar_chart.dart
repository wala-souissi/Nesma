import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../utils/formatters.dart';

/// The "الصابة في كل نهار" bar chart of the reference: one bar per day, value
/// above, date below, light-to-secondary green gradient.
///
/// [days] goes from oldest to today. In RTL the oldest day is on the right,
/// exactly like the HTML version.
class WeeklyBarChart extends StatelessWidget {
  const WeeklyBarChart({super.key, required this.days});

  final List<(DateTime, double)> days;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final max = days.fold<double>(1, (m, d) => d.$2 > m ? d.$2 : m);
    final small = TextStyle(fontSize: 11, color: p.muted);

    return SizedBox(
      height: 200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (day, value) in days)
            Expanded(
              child: Semantics(
                label: '${Fmt.day(day)}: ${Fmt.kg(value)}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(value > 0 ? Fmt.number(value) : '', style: small),
                      const SizedBox(height: 4),
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: (value / max).clamp(0.015, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [p.greenLight, p.greenSecondary],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Day number above the month so narrow bars never
                      // cut the label ("30" / "نوفمبر").
                      Text(
                        '${day.day}\n${Fmt.month(day)}',
                        style: small.copyWith(height: 1.2),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
