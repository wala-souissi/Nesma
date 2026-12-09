import 'package:url_launcher/url_launcher.dart';

/// Opens the phone's own dialer with the number filled in. No call is made
/// or simulated inside NESMA: the buyer presses "call" in the dialer.
abstract final class PhoneLauncher {
  /// Returns false when no dialer app could be opened.
  static Future<bool> dial(String phoneNumber) async {
    final digits = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: digits);
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}
