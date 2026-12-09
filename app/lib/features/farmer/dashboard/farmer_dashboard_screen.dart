import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../models/harvest_label.dart';
import '../../../models/harvest_record.dart';
import '../../../services/app_clock.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../../shared/widgets/weekly_bar_chart.dart';
import '../../authentication/session_controller.dart';
import '../cart_connection/cart_connection_controller.dart';

/// "الرئيسية": greeting, cart status, totals, per-product totals and the
/// 7-day chart.
class FarmerDashboardScreen extends StatelessWidget {
  const FarmerDashboardScreen({super.key, required this.onOpenCart});

  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    final harvests = context.watch<List<HarvestRecord>?>();
    final labels = context.watch<List<HarvestLabel>?>();
    final now = context.watch<AppClock>().now();
    if (user == null || harvests == null || labels == null) {
      return const LoadingView();
    }

    final stats = DashboardStats.compute(
      harvests: harvests,
      labels: labels,
      now: now,
    );
    final p = context.nesma;

    return PageBody(
      title: AppStrings.greeting(user.firstName),
      children: [
        _CartStatusCard(cartId: user.cartId ?? '', onTap: onOpenCart),
        const SizedBox(height: 16),
        // On a phone the three stats sit side by side (compact), on a
        // tablet they get the reference's 190px minimum width.
        ResponsiveGrid(
          minItemWidth: 100,
          gap: 10,
          children: [
            StatCard(
              compact: true,
              label: AppStrings.todayHarvest,
              value: Fmt.kg(stats.today),
            ),
            StatCard(
              compact: true,
              label: AppStrings.last7Days,
              value: Fmt.kg(stats.week),
            ),
            StatCard(
              compact: true,
              label: AppStrings.activePubs,
              value: '${stats.activeLabels}',
            ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          minItemWidth: 100,
          gap: 10,
          children: [
            for (final product in user.selectedProducts)
              NesmaCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Column(
                  children: [
                    ProductThumb(product),
                    const SizedBox(height: 8),
                    Text(
                      AppStrings.productWeek(product),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Fmt.kg(stats.weekByProduct[product] ?? 0),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: p.heading,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        NesmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle(AppStrings.dailyChartTitle),
              WeeklyBarChart(days: stats.days),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pure calculation, kept out of the widget so it can be unit tested.
class DashboardStats {
  DashboardStats._(
    this.days,
    this.today,
    this.week,
    this.activeLabels,
    this.weekByProduct,
  );

  /// Oldest → today, 7 entries.
  final List<(DateTime, double)> days;
  final double today;
  final double week;
  final int activeLabels;
  final Map<String, double> weekByProduct;

  static DashboardStats compute({
    required List<HarvestRecord> harvests,
    required List<HarvestLabel> labels,
    required DateTime now,
  }) {
    final today = dayStart(now);
    final weekStart = today.subtract(const Duration(days: 6));
    final days = [
      for (var i = 6; i >= 0; i--) (today.subtract(Duration(days: i)), 0.0),
    ];
    final byProduct = <String, double>{};

    for (final h in harvests) {
      final d = dayStart(h.harvestedAt);
      if (d.isBefore(weekStart) || d.isAfter(today)) continue;
      final idx = days.indexWhere((e) => e.$1 == d);
      if (idx >= 0) days[idx] = (d, days[idx].$2 + h.quantity);
      byProduct[h.productName] = (byProduct[h.productName] ?? 0) + h.quantity;
    }

    return DashboardStats._(
      days,
      days.last.$2,
      days.fold(0, (s, d) => s + d.$2),
      labels.where((l) => l.isActiveAt(now)).length,
      byProduct,
    );
  }
}

class _CartStatusCard extends StatelessWidget {
  const _CartStatusCard({required this.cartId, required this.onTap});
  final String cartId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartConnectionController>();
    final p = context.nesma;
    final connected = cart.isConnected;
    return NesmaCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: connected ? p.greenSecondary : StatusColors.danger,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🛒 ${AppStrings.navCart} · ${connected ? AppStrings.cartConnected : AppStrings.cartDisconnected}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                LtrText(cartId, style: TextStyle(color: p.muted, fontSize: 13)),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_ios, size: 16, color: p.muted),
        ],
      ),
    );
  }
}
