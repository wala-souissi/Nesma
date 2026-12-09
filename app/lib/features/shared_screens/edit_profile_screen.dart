import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../shared/utils/validators.dart';
import '../../shared/widgets/labeled_field.dart';
import '../../shared/widgets/nesma_header.dart';
import '../../shared/widgets/nesma_widgets.dart';
import '../authentication/session_controller.dart';

/// Edit name, phone and address. Used by both farmers and buyers (the address
/// is optional for buyers).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _first, _last, _phone, _address;
  late final bool _isFarmer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<SessionController>().user!;
    _isFarmer = u.isFarmer;
    _first = TextEditingController(text: u.firstName);
    _last = TextEditingController(text: u.lastName);
    _phone = TextEditingController(text: u.phoneNumber);
    _address = TextEditingController(text: u.address);
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await context.read<SessionController>().updateProfile(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        phoneNumber: Validators.normalizePhone(_phone.text)!,
        address: _address.text.trim(),
      );
      if (mounted) showMessage(context, AppStrings.saved);
      navigator.pop();
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const NesmaHeader(showBack: true),
      body: PageBody(
        title: AppStrings.editInfo,
        children: [
          NesmaCard(
            child: Form(
              key: _form,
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
                    validator: Validators.phone,
                  ),
                  LabeledField(
                    label: AppStrings.address,
                    controller: _address,
                    hint: AppStrings.addressHint,
                    validator: _isFarmer ? Validators.required : null,
                  ),
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: AppStrings.save,
                    loading: _busy,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
