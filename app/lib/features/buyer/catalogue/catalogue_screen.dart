import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../models/harvest_label.dart';
import '../../../services/app_clock.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import 'catalogue_filter.dart';
import 'label_card.dart';

/// "الكتالوج": every active label from every farmer, with search and filters.
class CatalogueScreen extends StatefulWidget {
  const CatalogueScreen({super.key});

  @override
  State<CatalogueScreen> createState() => _CatalogueScreenState();
}

class _CatalogueScreenState extends State<CatalogueScreen> {
  CatalogueFilter _filter = const CatalogueFilter();

  @override
  Widget build(BuildContext context) {
    final labels = context.watch<List<HarvestLabel>?>();
    final now = context.watch<AppClock>().now();
    if (labels == null) return const LoadingView();

    final (types, regions) = CatalogueFilter.options(labels, now);
    final results = _filter.apply(labels, now);
    final p = context.nesma;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
          sliver: SliverList.list(
            children: [
              const PageTitle(AppStrings.catalogueTitle),
              TextField(
                decoration: const InputDecoration(
                  hintText: AppStrings.searchCatalogue,
                ),
                textInputAction: TextInputAction.search,
                onChanged: (v) =>
                    setState(() => _filter = _filter.copyWith(query: v)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _Dropdown(
                      allLabel: AppStrings.allTypes,
                      value: types.contains(_filter.productType)
                          ? _filter.productType
                          : null,
                      options: types,
                      onChanged: (v) => setState(
                        () => _filter = _filter.copyWith(productType: () => v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Dropdown(
                      allLabel: AppStrings.allRegions,
                      value: regions.contains(_filter.region)
                          ? _filter.region
                          : null,
                      options: regions,
                      onChanged: (v) => setState(
                        () => _filter = _filter.copyWith(region: () => v),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                AppStrings.pubCount(results.length),
                style: TextStyle(color: p.muted, fontSize: 14),
              ),
              const SizedBox(height: 10),
              if (results.isEmpty)
                const EmptyState(AppStrings.noResults, emoji: '🔍'),
            ],
          ),
        ),
        if (results.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            sliver: SliverLayoutBuilder(
              builder: (context, c) {
                // Same as `repeat(auto-fill, minmax(250px, 1fr))` in the reference.
                final cols = ((c.crossAxisExtent + 16) / (250 + 16))
                    .floor()
                    .clamp(1, 4);
                if (cols == 1) {
                  return SliverList.separated(
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (_, i) =>
                        LabelCard(label: results[i], now: now),
                  );
                }
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    mainAxisExtent: 380,
                  ),
                  itemCount: results.length,
                  itemBuilder: (_, i) => LabelCard(label: results[i], now: now),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _Dropdown extends StatelessWidget {
  const _Dropdown({
    required this.allLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String allLabel;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      initialValue: value,
      isExpanded: true,
      borderRadius: BorderRadius.circular(12),
      dropdownColor: context.nesma.card,
      items: [
        DropdownMenuItem<String?>(value: null, child: Text(allLabel)),
        for (final o in options)
          DropdownMenuItem<String?>(value: o, child: Text(o)),
      ],
      onChanged: onChanged,
    );
  }
}
