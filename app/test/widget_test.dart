import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nesma/app/app.dart';
import 'package:nesma/app/app_config.dart';
import 'package:nesma/l10n/app_strings.dart';

/// Navigation smoke tests on the demo data.
void main() {
  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    AppConfig.demoMode = true;
    await tester.pumpWidget(NesmaApp.demo());
    await tester.pumpAndSettle();
  }

  Future<void> signInAs(WidgetTester tester, String roleButton) async {
    await tester.tap(find.text(roleButton));
    await tester.pumpAndSettle();
    // Demo credentials are pre-filled.
    await tester.tap(find.widgetWithText(ElevatedButton, AppStrings.signIn));
    await tester.pumpAndSettle();
  }

  testWidgets('welcome screen offers both personas', (tester) async {
    await openApp(tester);
    expect(find.text(AppStrings.iAmFarmer), findsOneWidget);
    expect(find.text(AppStrings.iAmBuyer), findsOneWidget);
  });

  testWidgets('farmer signs in and navigates every tab', (tester) async {
    await openApp(tester);
    await signInAs(tester, AppStrings.iAmFarmer);

    expect(find.text(AppStrings.greeting('سلمى')), findsOneWidget);
    expect(find.text(AppStrings.todayHarvest), findsOneWidget);

    for (final (tab, title) in [
      (AppStrings.navDaily, AppStrings.dailyTitle),
      (AppStrings.navPubs, AppStrings.myPubsTitle),
      (AppStrings.navCart, AppStrings.cartTitle),
    ]) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.text(title), findsWidgets);
    }

    await tester.tap(find.text(AppStrings.navProfile).last);
    await tester.pumpAndSettle();
    expect(find.text('سلمى بن علي'), findsOneWidget);
  });

  testWidgets('buyer signs in and sees the catalogue', (tester) async {
    await openApp(tester);
    await signInAs(tester, AppStrings.iAmBuyer);

    expect(find.text(AppStrings.catalogueTitle), findsWidgets);
    expect(find.text(AppStrings.callFarmer), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'مريم');
    await tester.pumpAndSettle();
    expect(find.text('مريم الطرابلسي'), findsOneWidget);
    expect(find.text(AppStrings.pubCount(1)), findsOneWidget);
  });
}
