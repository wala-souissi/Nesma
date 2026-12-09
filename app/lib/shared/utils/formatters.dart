import '../../l10n/app_strings.dart';
import '../constants/label_rules.dart';

/// Tunisian month names, as in the design reference.
const _tnMonths = [
  'جانفي', 'فيفري', 'مارس', 'أفريل', 'ماي', 'جوان', //
  'جويلية', 'أوت', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

abstract final class Fmt {
  /// "6 ديسمبر" or "6 ديسمبر 2026".
  static String day(DateTime d, {bool withYear = false}) {
    final base = '${d.day} ${_tnMonths[d.month - 1]}';
    return withYear ? '$base ${d.year}' : base;
  }

  /// "ديسمبر"
  static String month(DateTime d) => _tnMonths[d.month - 1];

  /// "10:05"
  static String time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// "6 ديسمبر 2026 · 10:05"
  static String dateTime(DateTime d) =>
      '${day(d, withYear: true)} · ${time(d)}';

  /// "60 كلغ", "0.85 كلغ"
  static String kg(double q) => '${number(q)} ${AppStrings.kg}';

  static String number(double q) {
    if (q == q.roundToDouble()) return q.toInt().toString();
    return q.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  }

  /// Remaining validity, in the wording of the reference ("باقي 3 أيام",
  /// "باقي نهار"), plus hours for the last day.
  static String remaining(Duration r) {
    if (r <= Duration.zero) return AppStrings.statusExpired;
    final hours = (r.inMinutes / 60).ceil();
    if (hours < 24) return hours <= 1 ? 'باقي ساعة' : 'باقي $hours سوايع';
    final days = (r.inHours / 24).ceil();
    return days == 1 ? 'باقي نهار' : 'باقي $days أيام';
  }

  static bool isExpiringSoon(Duration r) => r <= LabelRules.expiringSoon;
}

/// Start of the local calendar day.
DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
