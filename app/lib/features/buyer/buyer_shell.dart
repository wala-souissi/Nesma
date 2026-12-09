import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/harvest_repository.dart';
import '../../l10n/app_strings.dart';
import '../../models/harvest_label.dart';
import '../../services/app_clock.dart';
import '../../shared/widgets/nesma_bottom_nav.dart';
import '../../shared/widgets/nesma_header.dart';
import 'catalogue/catalogue_screen.dart';
import 'profile/buyer_profile_screen.dart';

/// The buyer space: catalogue + profile.
class BuyerShell extends StatefulWidget {
  const BuyerShell({super.key});

  @override
  State<BuyerShell> createState() => _BuyerShellState();
}

class _BuyerShellState extends State<BuyerShell> {
  int _index = 0;

  static const _items = [
    NesmaNavItem('🛒', AppStrings.catalogueTitle),
    NesmaNavItem('👤', AppStrings.navProfile),
  ];

  @override
  Widget build(BuildContext context) {
    return StreamProvider<List<HarvestLabel>?>(
      // The query only fetches labels not yet expired; labels that expire
      // while the screen is open are hidden by the clock-based filter.
      create: (context) => context
          .read<HarvestRepository>()
          .watchCatalogueLabels(activeAfter: context.read<AppClock>().now()),
      initialData: null,
      catchError: (_, _) => const [],
      child: Scaffold(
        appBar: const NesmaHeader(spaceLabel: AppStrings.buyerSpace),
        body: IndexedStack(
          index: _index,
          children: const [CatalogueScreen(), BuyerProfileScreen()],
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
