import 'package:flutter_test/flutter_test.dart';
import 'package:nesma/features/buyer/catalogue/catalogue_filter.dart';
import 'package:nesma/features/farmer/dashboard/farmer_dashboard_screen.dart';
import 'package:nesma/models/harvest_label.dart';
import 'package:nesma/models/harvest_record.dart';
import 'package:nesma/shared/constants/label_rules.dart';
import 'package:nesma/shared/utils/formatters.dart';
import 'package:nesma/shared/utils/validators.dart';

HarvestLabel label({
  required String id,
  required DateTime publishedAt,
  String farmer = 'سلمى بن علي',
  String address = 'طريق قربة، نابل',
  List<String> products = const ['طماطم'],
}) => HarvestLabel(
  id: id,
  farmerId: 'f-$id',
  farmerName: farmer,
  farmerPhone: '+216 22 345 678',
  farmerAddress: address,
  items: [for (final p in products) LabelItem(productName: p, quantity: 10)],
  harvestedAt: publishedAt,
  publishedAt: publishedAt,
  expiresAt: publishedAt.add(LabelRules.validity),
  cartId: 'NESMA-CART-0142',
  sessionId: 's-$id',
);

void main() {
  final now = DateTime(2026, 12, 6, 12);

  group('7-day expiration', () {
    test('label is active until exactly 7 days after publication', () {
      final l = label(id: 'a', publishedAt: now);
      expect(l.isActiveAt(now.add(const Duration(days: 6, hours: 23))), isTrue);
      expect(l.isActiveAt(now.add(const Duration(days: 7))), isFalse);
      expect(l.remainingAt(now.add(const Duration(days: 8))), Duration.zero);
    });

    test('remaining text follows the reference wording', () {
      expect(Fmt.remaining(const Duration(days: 3)), 'باقي 3 أيام');
      expect(Fmt.remaining(const Duration(hours: 30)), 'باقي 2 أيام');
      expect(Fmt.remaining(const Duration(hours: 24)), 'باقي نهار');
      expect(Fmt.remaining(const Duration(hours: 5)), 'باقي 5 سوايع');
      expect(Fmt.isExpiringSoon(const Duration(days: 2)), isTrue);
      expect(Fmt.isExpiringSoon(const Duration(days: 3)), isFalse);
    });
  });

  group('catalogue filter', () {
    final labels = [
      label(id: '1', publishedAt: now.subtract(const Duration(days: 1))),
      label(
        id: '2',
        publishedAt: now.subtract(const Duration(days: 2)),
        farmer: 'مريم الطرابلسي',
        address: 'نهج الزياتين، بنزرت',
        products: ['بطاطا', 'فلفل'],
      ),
      label(id: 'old', publishedAt: now.subtract(const Duration(days: 8))),
    ];

    test('expired labels are never shown', () {
      final r = const CatalogueFilter().apply(labels, now);
      expect(r.map((l) => l.id), ['1', '2']);
    });

    test('search matches product or farmer name', () {
      expect(
        const CatalogueFilter(query: 'فلفل').apply(labels, now).single.id,
        '2',
      );
      expect(
        const CatalogueFilter(query: 'مريم').apply(labels, now).single.id,
        '2',
      );
      expect(
        const CatalogueFilter(query: 'سلمى').apply(labels, now).single.id,
        '1',
      );
    });

    test('type and region filters', () {
      expect(
        const CatalogueFilter(productType: 'بطاطا')
            .apply(labels, now)
            .single
            .id,
        '2',
      );
      expect(
        const CatalogueFilter(region: 'نابل').apply(labels, now).single.id,
        '1',
      );
    });

    test('filter options come from active labels only', () {
      final (types, regions) = CatalogueFilter.options(labels, now);
      expect(types, containsAll(['بطاطا', 'فلفل', 'طماطم']));
      expect(regions, ['بنزرت', 'نابل']);
    });
  });

  test('dashboard totals', () {
    HarvestRecord h(int ago, String p, double q) => HarvestRecord(
      id: '$ago$p',
      farmerId: 'f',
      productName: p,
      quantity: q,
      harvestedAt: now.subtract(Duration(days: ago)),
      cartId: 'c',
      sessionId: 's$ago',
    );
    final stats = DashboardStats.compute(
      harvests: [
        h(0, 'طماطم', 10),
        h(0, 'فلفل', 5),
        h(3, 'طماطم', 20),
        h(9, 'طماطم', 99),
      ],
      labels: [label(id: 'x', publishedAt: now)],
      now: now,
    );
    expect(stats.today, 15);
    expect(stats.week, 35);
    expect(stats.weekByProduct['طماطم'], 30);
    expect(stats.activeLabels, 1);
    expect(stats.days.length, 7);
  });

  test('phone and cart id validation', () {
    expect(Validators.normalizePhone('22345678'), '+216 22 345 678');
    expect(Validators.normalizePhone('+216 22 345 678'), '+216 22 345 678');
    expect(Validators.normalizePhone('1234'), isNull);
    expect(Validators.cartId('nesma-cart-0142'), isNull);
    expect(Validators.cartId('CART-1'), isNotNull);
  });
}
