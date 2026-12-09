import '../../models/app_user.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';
import '../../shared/constants/label_rules.dart';

/// Sample data for demo mode only, reproducing the people and harvests of the
/// HTML design reference. Dates are generated relative to the current time so
/// the remaining-validity badges always look realistic.
///
/// Demo accounts (password `demo1234`):
///   - farmer: salma@nesma.demo
///   - buyer:  karima@nesma.demo
class DemoData {
  DemoData._(
    this.users,
    this.passwords,
    this.harvests,
    this.labels,
    this.carts,
  );

  final List<AppUser> users;
  final Map<String, String> passwords;
  final List<HarvestRecord> harvests;
  final List<HarvestLabel> labels;
  final Map<String, String?> carts;

  static const demoPassword = 'demo1234';
  static const farmerEmail = 'salma@nesma.demo';
  static const buyerEmail = 'karima@nesma.demo';

  static DemoData build(DateTime now) {
    final created = now.subtract(const Duration(days: 40));

    final salma = AppUser(
      uid: 'demo-farmer-salma',
      role: UserRole.farmer,
      email: farmerEmail,
      firstName: 'سلمى',
      lastName: 'بن علي',
      phoneNumber: '+216 22 345 678',
      address: 'طريق قربة، نابل',
      createdAt: created,
      updatedAt: created,
      selectedProducts: const ['بطاطا', 'طماطم', 'فلفل'],
      cartId: 'NESMA-CART-0142',
      configurationUpdatedAt: created,
    );
    final karima = AppUser(
      uid: 'demo-buyer-karima',
      role: UserRole.buyer,
      email: buyerEmail,
      firstName: 'كريمة',
      lastName: 'حداد',
      phoneNumber: '+216 71 555 019',
      address: 'تونس',
      createdAt: created,
      updatedAt: created,
    );

    final harvests = <HarvestRecord>[];
    final labels = <HarvestLabel>[];

    // Salma's sessions: (days ago, [(product, kg)]).
    const salmaSessions = <(int, List<(String, double)>)>[
      (0, [('طماطم', 25), ('فلفل', 15)]),
      (1, [('طماطم', 60), ('بطاطا', 20)]),
      (2, [('بطاطا', 85)]),
      (3, [('فلفل', 40)]),
      (4, [('طماطم', 70)]),
      (5, [('بطاطا', 55)]),
      (6, [('فلفل', 90)]),
      (8, [('طماطم', 45)]), // already expired: hidden everywhere
    ];
    for (final (ago, items) in salmaSessions) {
      final sessionId = 'demo-session-salma-$ago';
      final harvestedAt = now.subtract(Duration(days: ago, hours: 3));
      var n = 0;
      for (final (product, qty) in items) {
        harvests.add(
          HarvestRecord(
            id: '$sessionId-${n++}',
            farmerId: salma.uid,
            productName: product,
            quantity: qty,
            harvestedAt: harvestedAt.add(Duration(minutes: 20 * n)),
            cartId: salma.cartId!,
            sessionId: sessionId,
          ),
        );
      }
      labels.add(
        _label(
          id: 'demo-label-salma-$ago',
          farmer: salma,
          items: [
            for (final (p, q) in items) LabelItem(productName: p, quantity: q),
          ],
          harvestedAt: harvestedAt,
          sessionId: sessionId,
        ),
      );
    }

    // Other farmers from the reference catalogue:
    // (first, last, product, raw quantity, days ago, address, phone).
    const others = <(String, String, String, int, int, String, String)>[
      (
        'مريم',
        'الطرابلسي',
        'بطاطا',
        900,
        2,
        'نهج الزياتين، بنزرت',
        '98 120 441',
      ),
      ('فاطمة', 'الجلاصي', 'فلفل', 200, 1, 'طريق سوسة، القيروان', '50 777 213'),
      ('عائشة', 'الغربي', 'تمر', 650, 3, 'حي النصر، قابس', '29 654 380'),
      ('هاجر', 'المجري', 'زيتون', 240, 0, 'طريق قابس، صفاقس', '53 908 112'),
      (
        'نادية',
        'الدريدي',
        'بطاطا',
        800,
        5,
        'حي النور، سيدي بوزيد',
        '95 331 004',
      ),
      ('ريم', 'الكافي', 'برتقال', 420, 4, 'طريق الحمامات، نابل', '55 214 690'),
      ('سنية', 'الحمدي', 'فلفل', 300, 1, 'طريق المهدية، المهدية', '92 481 337'),
      ('أمينة', 'بن صالح', 'بطاطا', 1200, 0, 'عين دراهم، جندوبة', '97 662 105'),
      ('حسناء', 'العياري', 'فلفل', 180, 2, 'الوسلاتية، القيروان', '24 509 871'),
      ('ليلى', 'الشابي', 'بصل', 500, 6, 'المكنين، المنستير', '52 336 744'),
      ('وفاء', 'بوعزيزي', 'بطاطا', 750, 1, 'المزونة، سيدي بوزيد', '99 410 258'),
      ('منية', 'الزرلي', 'زيتون', 260, 3, 'طريق مدنين، جرجيس', '21 884 603'),
      ('مروى', 'الهمامي', 'برتقال', 580, 0, 'قليبية، نابل', '58 127 449'),
      ('سلوى', 'بن عمر', 'بطاطا', 430, 4, 'سيدي ثابت، أريانة', '94 207 916'),
      ('عبير', 'الخليفي', 'بطيخ', 700, 2, 'الصخيرة، صفاقس', '26 773 081'),
      ('نجوى', 'الماجري', 'زيتون', 150, 5, 'الحنشة، صفاقس', '50 019 372'),
      ('فتيحة', 'العبيدي', 'بطاطا', 980, 1, 'تالة، القصرين', '93 558 140'),
      ('سامية', 'الورفلي', 'تمر', 360, 3, 'مطماطة، قابس', '28 645 297'),
      ('رحاب', 'الجبالي', 'بصل', 220, 0, 'بوسالم، جندوبة', '55 902 668'),
      ('آمال', 'العوني', 'برتقال', 540, 6, 'تاكلسة، نابل', '96 331 825'),
      ('بسمة', 'سعيدان', 'بطيخ', 460, 2, 'القلعة الكبرى، سوسة', '22 410 593'),
      ('يسرى', 'الفرجاني', 'زيتون', 310, 4, 'السواسي، المهدية', '54 786 120'),
      (
        'كوثر',
        'الدخلاوي',
        'بطاطا',
        600,
        9,
        'باجة الجنوبية، باجة',
        '98 004 117',
      ),
      ('هالة', 'التليلي', 'طماطم', 300, 8, 'المرناقية، منوبة', '25 339 004'),
    ];
    for (var i = 0; i < others.length; i++) {
      final (first, last, product, raw, ago, address, phone) = others[i];
      final farmer = AppUser(
        uid: 'demo-farmer-$i',
        role: UserRole.farmer,
        email: 'farmer$i@nesma.demo',
        firstName: first,
        lastName: last,
        phoneNumber: '+216 $phone',
        address: address,
        createdAt: created,
        updatedAt: created,
        cartId: 'NESMA-CART-${(200 + i).toString().padLeft(4, '0')}',
      );
      // Same quantity formula as the reference: 20 + (raw/10 % 17) * 5.
      final qty = 20 + ((raw ~/ 10) % 17) * 5.0;
      final items = [LabelItem(productName: product, quantity: qty)];
      // Every fourth farmer also harvested a second product.
      if (i % 4 == 1) {
        items.add(const LabelItem(productName: 'طماطم', quantity: 30));
      }
      labels.add(
        _label(
          id: 'demo-label-$i',
          farmer: farmer,
          items: items,
          harvestedAt: now.subtract(Duration(days: ago, hours: 2 + i % 5)),
          sessionId: 'demo-session-$i',
        ),
      );
    }

    harvests.sort((a, b) => b.harvestedAt.compareTo(a.harvestedAt));
    labels.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));

    return DemoData._(
      [salma, karima],
      {farmerEmail: demoPassword, buyerEmail: demoPassword},
      harvests,
      labels,
      {
        'NESMA-CART-0142': salma.uid,
        // Free carts that new demo farmers can link during onboarding.
        'NESMA-CART-0143': null,
        'NESMA-CART-0144': null,
        'NESMA-CART-0145': null,
      },
    );
  }

  static HarvestLabel _label({
    required String id,
    required AppUser farmer,
    required List<LabelItem> items,
    required DateTime harvestedAt,
    required String sessionId,
  }) {
    final publishedAt = harvestedAt.add(const Duration(minutes: 30));
    return HarvestLabel(
      id: id,
      farmerId: farmer.uid,
      farmerName: farmer.fullName,
      farmerPhone: farmer.phoneNumber,
      farmerAddress: farmer.address,
      items: items,
      harvestedAt: harvestedAt,
      publishedAt: publishedAt,
      expiresAt: publishedAt.add(LabelRules.validity),
      cartId: farmer.cartId ?? '',
      sessionId: sessionId,
    );
  }
}
