import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../data/auth_repository.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/constants/label_rules.dart';
import '../../../shared/utils/validators.dart';
import '../../../shared/widgets/labeled_field.dart';
import '../../../shared/widgets/nesma_header.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../../shared/widgets/product_picker.dart';
import '../../authentication/session_controller.dart';

/// First-time configuration of a farmer: profile → 3 products → cart ID.
class FarmerOnboardingScreen extends StatefulWidget {
  const FarmerOnboardingScreen({super.key});

  @override
  State<FarmerOnboardingScreen> createState() => _FarmerOnboardingScreenState();
}

class _FarmerOnboardingScreenState extends State<FarmerOnboardingScreen> {
  final _profileForm = GlobalKey<FormState>();
  final _cartForm = GlobalKey<FormState>();
  late final TextEditingController _first, _last, _phone, _address, _cart;
  List<String> _products = [];
  int _step = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<SessionController>().user;
    _first = TextEditingController(text: u?.firstName);
    _last = TextEditingController(text: u?.lastName);
    _phone = TextEditingController(text: u?.phoneNumber);
    _address = TextEditingController(text: u?.address);
    _cart = TextEditingController(text: u?.cartId);
    _products = List.of(u?.selectedProducts ?? const []);
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _address, _cart]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _next() async {
    switch (_step) {
      case 0:
        if (_profileForm.currentState!.validate()) setState(() => _step = 1);
      case 1:
        if (_products.length != LabelRules.productButtonCount) {
          showMessage(context, AppStrings.needThreeProducts);
        } else {
          setState(() => _step = 2);
        }
      case 2:
        await _finish();
    }
  }

  Future<void> _finish() async {
    if (!_cartForm.currentState!.validate()) return;
    setState(() => _busy = true);
    final session = context.read<SessionController>();
    final cartId = Validators.normalizeCartId(_cart.text);
    try {
      await session.verifyCart(cartId);
      await session.completeFarmerSetup(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        phoneNumber: Validators.normalizePhone(_phone.text)!,
        address: _address.text.trim(),
        products: _products,
        cartId: cartId,
      );
      // The root gate now shows the farmer space.
    } on AuthFailure catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) showMessage(context, AppStrings.errorGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final steps = [
      AppStrings.stepProfile,
      AppStrings.stepProducts,
      AppStrings.stepCart,
    ];

    return Scaffold(
      appBar: const NesmaHeader(spaceLabel: AppStrings.farmerSpace),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                children: [
                  const PageTitle(AppStrings.onboardingTitle),
                  _StepIndicator(labels: steps, current: _step),
                  const SizedBox(height: 18),
                  switch (_step) {
                    0 => _profileStep(),
                    1 => _productsStep(p),
                    _ => _cartStep(p),
                  },
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: p.card,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => setState(() => _step--),
                        child: const Text(AppStrings.back),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ] else ...[
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => context.read<SessionController>().signOut(),
                      child: const Text(AppStrings.signOut),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: PrimaryButton(
                      label: _step == 2 ? AppStrings.finish : AppStrings.next,
                      loading: _busy,
                      onPressed: _next,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileStep() {
    return NesmaCard(
      child: Form(
        key: _profileForm,
        child: Column(
          children: [
            LabeledField(
              label: AppStrings.firstName,
              controller: _first,
              validator: Validators.required,
            ),
            LabeledField(
              label: AppStrings.lastName,
              controller: _last,
              validator: Validators.required,
            ),
            LabeledField(
              label: AppStrings.phone,
              controller: _phone,
              ltr: true,
              keyboard: TextInputType.phone,
              hint: '22 345 678',
              validator: Validators.phone,
            ),
            LabeledField(
              label: AppStrings.address,
              controller: _address,
              hint: AppStrings.addressHint,
              validator: Validators.required,
            ),
          ],
        ),
      ),
    );
  }

  Widget _productsStep(NesmaPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(AppStrings.chooseThreeProducts),
        Text(
          AppStrings.chooseThreeProductsBody,
          style: TextStyle(color: p.muted),
        ),
        const SizedBox(height: 12),
        ProductPicker(
          selected: _products,
          onChanged: (v) => setState(() => _products = v),
        ),
      ],
    );
  }

  Widget _cartStep(NesmaPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NesmaCard(
          child: Form(
            key: _cartForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '🛒',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 42),
                ),
                const SectionTitle(AppStrings.linkCartTitle),
                Text(AppStrings.linkCartBody, style: TextStyle(color: p.muted)),
                LabeledField(
                  label: AppStrings.cartId,
                  controller: _cart,
                  ltr: true,
                  hint: 'NESMA-CART-0143',
                  capitalization: TextCapitalization.characters,
                  validator: Validators.cartId,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle(AppStrings.buttonMapping),
        ButtonMappingTable(products: _products),
      ],
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.labels, required this.current});
  final List<String> labels;
  final int current;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= current ? p.greenSecondary : p.border,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${i + 1}. ${labels[i]}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: i == current
                        ? FontWeight.w800
                        : FontWeight.w500,
                    color: i <= current ? p.heading : p.muted,
                  ),
                ),
              ],
            ),
          ),
          if (i < labels.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }
}
