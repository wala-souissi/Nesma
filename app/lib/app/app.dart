import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/auth_repository.dart';
import '../data/demo/demo_auth_repository.dart';
import '../data/demo/demo_harvest_repository.dart';
import '../data/demo/demo_store.dart';
import '../data/harvest_repository.dart';
import '../features/authentication/session_controller.dart';
import '../features/authentication/welcome_screen.dart';
import '../features/buyer/buyer_shell.dart';
import '../features/farmer/cart_connection/cart_connection_controller.dart';
import '../features/farmer/farmer_shell.dart';
import '../features/farmer/onboarding/farmer_onboarding_screen.dart';
import '../l10n/app_strings.dart';
import '../services/app_clock.dart';
import '../services/cart/ble_cart_link.dart';
import '../services/cart/mock_cart.dart';
import '../services/cart/pending_session_store.dart';
import '../shared/widgets/nesma_widgets.dart';
import 'app_config.dart';
import 'theme/app_theme.dart';

class NesmaApp extends StatelessWidget {
  /// Firebase or demo repositories are chosen in `main.dart`.
  const NesmaApp({super.key, required this.auth, required this.harvests});

  /// Demo data only (no Firebase): `--dart-define=NESMA_DEMO=true`, tests.
  factory NesmaApp.demo({Key? key}) {
    final store = DemoStore();
    return NesmaApp(
      key: key,
      auth: DemoAuthRepository(store),
      harvests: DemoHarvestRepository(store),
    );
  }

  final AuthRepository auth;
  final HarvestRepository harvests;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<HarvestRepository>.value(value: harvests),
        ChangeNotifierProvider(create: (_) => AppClock()),
        ChangeNotifierProvider(
          create: (context) =>
              SessionController(auth, context.read<AppClock>()),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final clock = context.read<AppClock>();
            return CartConnectionController(
              link: switch (AppConfig.cartMode) {
                CartMode.ble => BleCartLink(),
                CartMode.mock => MockCartLink(MockCartDevice(now: clock.now)),
                CartMode.none => null,
              },
              harvests: harvests,
              clock: clock,
              session: context.read<SessionController>(),
              store: AppConfig.demoMode
                  ? MemorySessionStore()
                  : SharedPrefsSessionStore(),
            );
          },
        ),
      ],
      child: MaterialApp(
        title: AppStrings.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        // Arabic + RTL by default. French and English are declared so the
        // Material widgets are ready when the app strings get translated.
        locale: const Locale('ar', 'TN'),
        supportedLocales: const [
          Locale('ar', 'TN'),
          Locale('ar'),
          Locale('fr'),
          Locale('en'),
        ],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const RootGate(),
      ),
    );
  }
}

/// Chooses the space from the session: welcome → onboarding → farmer or
/// buyer space. The two personas never share navigation.
class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final user = session.user;

    final Widget page;
    if (!session.ready) {
      page = const Scaffold(body: LoadingView());
    } else if (user == null) {
      page = const WelcomeScreen();
    } else if (user.isFarmer && !user.isFarmerConfigured) {
      page = const FarmerOnboardingScreen();
    } else if (user.isFarmer) {
      page = FarmerShell(key: ValueKey(user.uid), farmerId: user.uid);
    } else {
      page = BuyerShell(key: ValueKey(user.uid));
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: page,
    );
  }
}
