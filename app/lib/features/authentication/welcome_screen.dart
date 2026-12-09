import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../l10n/app_strings.dart';
import '../../models/app_user.dart';
import '../../shared/widgets/nesma_header.dart';
import '../../shared/widgets/nesma_widgets.dart';
import 'auth_screen.dart';

/// First screen: the user says whether she is a farmer or a buyer. The two
/// personas never share screens after this point.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _open(BuildContext context, UserRole role) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => AuthScreen(role: role)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Scaffold(
      appBar: const NesmaHeader(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                '🌱',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 56),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.welcomeTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: p.heading,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.welcomeBody,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, height: 1.5),
              ),
              const SizedBox(height: 28),
              _RoleCard(
                title: AppStrings.iAmFarmer,
                hint: AppStrings.iAmFarmerHint,
                onTap: () => _open(context, UserRole.farmer),
              ),
              const SizedBox(height: 14),
              _RoleCard(
                title: AppStrings.iAmBuyer,
                hint: AppStrings.iAmBuyerHint,
                onTap: () => _open(context, UserRole.buyer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return NesmaCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: p.heading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(hint, style: TextStyle(color: p.muted)),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_ios, size: 18, color: p.muted),
        ],
      ),
    );
  }
}
