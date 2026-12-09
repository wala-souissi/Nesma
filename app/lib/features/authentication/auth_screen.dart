import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_config.dart';
import '../../app/theme/app_colors.dart';
import '../../data/auth_repository.dart';
import '../../data/demo/demo_data.dart';
import '../../l10n/app_strings.dart';
import '../../models/app_user.dart';
import '../../shared/utils/validators.dart';
import '../../shared/widgets/labeled_field.dart';
import '../../shared/widgets/nesma_header.dart';
import '../../shared/widgets/nesma_widgets.dart';
import 'session_controller.dart';

/// Login / registration card of the reference ("دخول الشاري").
///
/// Buyers give their name and phone when registering. Farmers only create the
/// account here; the onboarding then collects profile, products and cart.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.role});
  final UserRole role;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();

  bool _registering = false;
  bool _busy = false;
  bool _hidePassword = true;

  bool get _isFarmer => widget.role == UserRole.farmer;

  @override
  void initState() {
    super.initState();
    if (AppConfig.demoMode) _fillDemo();
  }

  void _fillDemo() {
    _email.text = _isFarmer ? DemoData.farmerEmail : DemoData.buyerEmail;
    _password.text = DemoData.demoPassword;
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _first, _last, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final session = context.read<SessionController>();
    final navigator = Navigator.of(context);
    try {
      if (_registering) {
        await session.register(
          email: _email.text.trim(),
          password: _password.text,
          role: widget.role,
          firstName: _first.text.trim(),
          lastName: _last.text.trim(),
          phoneNumber: _isFarmer ? '' : Validators.normalizePhone(_phone.text)!,
        );
      } else {
        await session.signIn(_email.text.trim(), _password.text);
      }
      navigator.popUntil((r) => r.isFirst);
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
    final title = _registering
        ? AppStrings.register
        : (_isFarmer
              ? AppStrings.farmerLoginTitle
              : AppStrings.buyerLoginTitle);
    final body = _isFarmer
        ? AppStrings.farmerLoginBody
        : AppStrings.buyerLoginBody;

    return Scaffold(
      appBar: const NesmaHeader(showBack: true),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: NesmaCard(
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _isFarmer ? '👩‍🌾' : '🛒',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 46),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: p.heading,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted),
                      ),
                      const SizedBox(height: 8),
                      if (_registering && !_isFarmer) ...[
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
                          validator: Validators.phone,
                          hint: '22 345 678',
                        ),
                      ],
                      LabeledField(
                        label: AppStrings.email,
                        controller: _email,
                        ltr: true,
                        keyboard: TextInputType.emailAddress,
                        validator: Validators.email,
                        autofill: const [AutofillHints.email],
                      ),
                      LabeledField(
                        label: AppStrings.password,
                        controller: _password,
                        ltr: true,
                        obscure: _hidePassword,
                        validator: Validators.password,
                        autofill: const [AutofillHints.password],
                        suffix: IconButton(
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                        ),
                      ),
                      const SizedBox(height: 18),
                      PrimaryButton(
                        label: _registering
                            ? AppStrings.createAccount
                            : AppStrings.signIn,
                        loading: _busy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _registering = !_registering;
                                if (_registering) {
                                  _email.clear();
                                  _password.clear();
                                } else if (AppConfig.demoMode) {
                                  _fillDemo();
                                }
                              }),
                        child: Text(
                          _registering
                              ? AppStrings.haveAccount
                              : AppStrings.noAccount,
                        ),
                      ),
                      if (AppConfig.demoMode && !_registering)
                        Text(
                          AppStrings.demoAccountsHint,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
