import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../services/cart/mock_cart.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';

/// The physical controls of the virtual test cart: three product buttons,
/// the scale, TARE and FINISH, plus "in range" to test offline harvesting.
/// Only shown when the app runs with the test cart.
class MockCartPanel extends StatelessWidget {
  const MockCartPanel({super.key, required this.device});
  final MockCartDevice device;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: device,
      builder: (context, _) {
        final p = context.nesma;
        final selected = device.selectedProduct;
        return Material(
          color: p.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: p.greenSecondary, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.mockPanel,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: p.heading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.mockPanelHint,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
                const SizedBox(height: 12),

                // The cart's LCD.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F3B2A),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected == null
                              ? 'Select veg'
                              : 'Button ${selected + 1}'
                                    '${selected < device.products.length ? ' · ${device.products[selected]}' : ''}',
                          style: const TextStyle(
                            color: Color(0xFFB8F5C8),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${device.scaleKg.toStringAsFixed(3)} kg',
                          style: const TextStyle(
                            color: Color(0xFFB8F5C8),
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Product buttons 1..3.
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _PadButton(
                          label:
                              '${i + 1}${i < device.products.length ? '\n${device.products[i]}' : ''}',
                          active: selected == i,
                          onPressed: () => device.pressProduct(i),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),

                // Scale.
                Row(
                  children: [
                    for (final kg in const [0.5, 1.0, 5.0]) ...[
                      if (kg != 0.5) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => device.addKg(kg),
                          child: LtrText('+${Fmt.kg(kg)}'),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: device.tare,
                        child: const Text(AppStrings.mockTare),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: device.pressFinish,
                        child: const Text(AppStrings.mockFinish),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(AppStrings.mockInRange),
                  subtitle: Text(AppStrings.mockStored(device.storedSessions)),
                  value: device.inRange,
                  onChanged: device.setInRange,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PadButton extends StatelessWidget {
  const _PadButton({
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Material(
      color: active ? p.green : p.greenPale,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Text(
            '🔘 $label',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : p.heading,
            ),
          ),
        ),
      ),
    );
  }
}
