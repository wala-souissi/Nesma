import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';

/// Text field with its label above it, as in `.login label` of the reference.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.ltr = false,
    this.obscure = false,
    this.keyboard,
    this.hint,
    this.suffix,
    this.autofill,
    this.capitalization = TextCapitalization.none,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;

  /// For emails, phone numbers and IDs typed in Latin characters.
  final bool ltr;
  final bool obscure;
  final TextInputType? keyboard;
  final String? hint;
  final Widget? suffix;
  final List<String>? autofill;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 14, color: context.nesma.muted),
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: controller,
            validator: validator,
            obscureText: obscure,
            keyboardType: keyboard,
            autofillHints: autofill,
            textCapitalization: capitalization,
            textDirection: ltr ? TextDirection.ltr : null,
            decoration: InputDecoration(
              hintText: hint,
              // Otherwise "22 345 678" is shown reversed in RTL.
              hintTextDirection: ltr ? TextDirection.ltr : null,
              suffixIcon: suffix,
            ),
          ),
        ],
      ),
    );
  }
}
