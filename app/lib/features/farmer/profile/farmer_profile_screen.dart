import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../../shared/widgets/product_picker.dart';
import '../../authentication/session_controller.dart';
import '../../shared_screens/edit_profile_screen.dart';
import '../cart_connection/cart_connection_controller.dart';
import 'season_products_screen.dart';

/// "الملف متاعي" (farmer).
class FarmerProfileScreen extends StatelessWidget {
  const FarmerProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const LoadingView();
    final p = context.nesma;

    return PageBody(
      title: AppStrings.myProfile,
      children: [
        NesmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InitialsAvatar(user.initials),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          AppStrings.farmerRole,
                          style: TextStyle(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              KeyValueList(
                entries: [
                  (AppStrings.phone, LtrText(user.phoneNumber)),
                  (AppStrings.address, Text('📍 ${user.address}')),
                  (AppStrings.cartId, LtrText(user.cartId ?? '')),
                  (AppStrings.email, LtrText(user.email)),
                  (
                    AppStrings.products,
                    Text(user.selectedProducts.join(' · ')),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EditProfileScreen(),
                  ),
                ),
                child: const Text(AppStrings.editInfo),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle(AppStrings.buttonMapping),
        ButtonMappingTable(products: user.selectedProducts),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SeasonProductsScreen(),
            ),
          ),
          child: const Text(AppStrings.changeSeason),
        ),
        const SizedBox(height: 24),
        TextButton(
          onPressed: () {
            context.read<CartConnectionController>().reset();
            context.read<SessionController>().signOut();
          },
          child: const Text(
            AppStrings.signOut,
            style: TextStyle(color: StatusColors.danger),
          ),
        ),
      ],
    );
  }
}
