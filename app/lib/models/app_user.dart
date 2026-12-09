import 'package:material_ui/material_ui.dart';

import '../shared/constants/label_rules.dart';

enum UserRole { farmer, buyer }

/// A user profile (Firestore `users/{uid}`). Farmer-only fields are empty for
/// buyers.
@immutable
class AppUser {
  const AppUser({
    required this.uid,
    required this.role,
    required this.email,
    this.firstName = '',
    this.lastName = '',
    this.phoneNumber = '',
    this.address = '',
    required this.createdAt,
    required this.updatedAt,
    this.selectedProducts = const [],
    this.cartId,
    this.configurationUpdatedAt,
  });

  final String uid;
  final UserRole role;
  final String email;
  final String firstName;
  final String lastName;
  final String phoneNumber;
  final String address;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Farmer only: the three seasonal products, in physical button order
  /// (index 0 = button 1).
  final List<String> selectedProducts;

  /// Farmer only: the linked cart, e.g. `NESMA-CART-0142`.
  final String? cartId;

  /// Farmer only: last time the seasonal products were changed.
  final DateTime? configurationUpdatedAt;

  bool get isFarmer => role == UserRole.farmer;

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    final a = firstName.isNotEmpty ? firstName.characters.first : '';
    final b = lastName.isNotEmpty ? lastName.characters.first : '';
    return '$a $b'.trim();
  }

  bool get hasBasicProfile =>
      firstName.isNotEmpty && lastName.isNotEmpty && phoneNumber.isNotEmpty;

  /// A farmer can only use the app once her profile, her three products and
  /// her cart are set.
  bool get isFarmerConfigured =>
      hasBasicProfile &&
      address.isNotEmpty &&
      selectedProducts.length == LabelRules.productButtonCount &&
      (cartId?.isNotEmpty ?? false);

  AppUser copyWith({
    String? firstName,
    String? lastName,
    String? phoneNumber,
    String? address,
    DateTime? updatedAt,
    List<String>? selectedProducts,
    String? cartId,
    DateTime? configurationUpdatedAt,
  }) {
    return AppUser(
      uid: uid,
      role: role,
      email: email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      address: address ?? this.address,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      selectedProducts: selectedProducts ?? this.selectedProducts,
      cartId: cartId ?? this.cartId,
      configurationUpdatedAt:
          configurationUpdatedAt ?? this.configurationUpdatedAt,
    );
  }
}
