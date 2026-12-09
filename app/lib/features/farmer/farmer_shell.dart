import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/harvest_repository.dart';
import '../../l10n/app_strings.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';
import '../../services/app_clock.dart';
import '../../shared/widgets/nesma_bottom_nav.dart';
import '../../shared/widgets/nesma_header.dart';
import 'cart_connection/cart_connection_screen.dart';
import 'dashboard/farmer_dashboard_screen.dart';
import 'daily_harvest/daily_harvest_screen.dart';
import 'profile/farmer_profile_screen.dart';
import 'publications/my_publications_screen.dart';

/// The farmer space: header + five tabs. It subscribes once to the farmer's
/// harvests and labels and shares them with all tabs.
class FarmerShell extends StatefulWidget {
  const FarmerShell({super.key, required this.farmerId});
  final String farmerId;

  @override
  State<FarmerShell> createState() => _FarmerShellState();
}

class _FarmerShellState extends State<FarmerShell> {
  int _index = 0;

  static const _cartTab = 3;
  static const _items = [
    NesmaNavItem('📊', AppStrings.navHome),
    NesmaNavItem('🗓️', AppStrings.navDaily),
    NesmaNavItem('📢', AppStrings.navPubs),
    NesmaNavItem('🛒', AppStrings.navCart),
    NesmaNavItem('👤', AppStrings.navProfile),
  ];

  @override
  void initState() {
    super.initState();
    // Spark plan: no server TTL, so the farmer's app deletes her expired
    // labels each time she opens it (allowed by the rules only once they
    // are expired by server time). Wait a moment so the server clock offset
    // measured at login is applied first.
    _cleanupTimer = Timer(const Duration(seconds: 5), _deleteExpiredLabels);
  }

  Timer? _cleanupTimer;

  @override
  void dispose() {
    _cleanupTimer?.cancel();
    super.dispose();
  }

  Future<void> _deleteExpiredLabels() async {
    if (!mounted) return;
    final repo = context.read<HarvestRepository>();
    final now = context.read<AppClock>().now();
    try {
      await repo.deleteExpiredLabels(farmerId: widget.farmerId, now: now);
    } catch (_) {
      // Offline or not allowed yet: try again next time the app opens.
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<HarvestRepository>();
    return MultiProvider(
      providers: [
        StreamProvider<List<HarvestRecord>?>(
          create: (_) => repo.watchFarmerHarvests(widget.farmerId),
          initialData: null,
          catchError: (_, _) => const [],
        ),
        StreamProvider<List<HarvestLabel>?>(
          create: (_) => repo.watchFarmerLabels(widget.farmerId),
          initialData: null,
          catchError: (_, _) => const [],
        ),
      ],
      child: Scaffold(
        appBar: const NesmaHeader(spaceLabel: AppStrings.farmerSpace),
        body: IndexedStack(
          index: _index,
          children: [
            FarmerDashboardScreen(
              onOpenCart: () => setState(() => _index = _cartTab),
            ),
            const DailyHarvestScreen(),
            const MyPublicationsScreen(),
            const CartConnectionScreen(),
            const FarmerProfileScreen(),
          ],
        ),
        bottomNavigationBar: NesmaBottomNav(
          items: _items,
          currentIndex: _index,
          onSelected: (i) => setState(() => _index = i),
        ),
      ),
    );
  }
}
