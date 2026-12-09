import '../../l10n/app_strings.dart';

/// Form validators returning an Arabic error message, or null when valid.
abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _cartId = RegExp(r'^NESMA-CART-\d{4}$');

  static String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? AppStrings.required : null;

  static String? email(String? v) {
    if (required(v) != null) return AppStrings.required;
    return _email.hasMatch(v!.trim()) ? null : AppStrings.invalidEmail;
  }

  static String? password(String? v) =>
      (v == null || v.length < 6) ? AppStrings.shortPassword : null;

  static String? phone(String? v) {
    if (required(v) != null) return AppStrings.required;
    return normalizePhone(v!) == null ? AppStrings.invalidPhone : null;
  }

  static String? cartId(String? v) {
    if (required(v) != null) return AppStrings.required;
    return _cartId.hasMatch(normalizeCartId(v!))
        ? null
        : AppStrings.invalidCartId;
  }

  /// Accepts "22345678", "22 345 678", "+216 22 345 678", "0021622345678"
  /// and returns "+216 22 345 678", or null if it is not a Tunisian number.
  static String? normalizePhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00216')) digits = digits.substring(5);
    if (digits.startsWith('216') && digits.length == 11) {
      digits = digits.substring(3);
    }
    if (digits.length != 8) return null;
    return '+216 ${digits.substring(0, 2)} ${digits.substring(2, 5)} ${digits.substring(5)}';
  }

  static String normalizeCartId(String raw) => raw.trim().toUpperCase();
}
