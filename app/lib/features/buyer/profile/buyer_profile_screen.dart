import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../authentication/session_controller.dart';
import '../../shared_screens/edit_profile_screen.dart';

/// "الملف متاعي" (buyer).
class BuyerProfileScreen extends StatelessWidget {
  const BuyerProfileScreen({super.key});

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
                          AppStrings.buyerRole,
                          style: TextStyle(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              KeyValueList(
                entries: [
                  (AppStrings.phone, LtrText(user.phoneNumber)),
                  (AppStrings.email, LtrText(user.email)),
                  if (user.address.isNotEmpty)
                    (AppStrings.address, Text('📍 ${user.address}')),
                  (
                    AppStrings.memberSince,
                    Text(Fmt.day(user.createdAt, withYear: true)),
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
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () => context.read<SessionController>().signOut(),
                child: const Text(AppStrings.signOut),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
