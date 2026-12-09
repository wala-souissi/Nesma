/// All user-facing text, in Tunisian Arabic like the design reference.
///
/// Keeping every string here means French or English can be added later by
/// turning this class into ARB files (`flutter gen-l10n`) without touching the
/// screens' logic.
abstract final class AppStrings {
  // App / header
  static const appName = 'نسمة';
  static const appTagline = 'الصابة الذكية، التتبّع والتعلّم';
  static const farmerSpace = 'فضاء الفلاحة';
  static const buyerSpace = 'فضاء الشاري';
  static const nextDay = '⏩ نهار زايد';
  static const nextDayDone = '⏩ فات نهار: المنشورات اللي فاتها 7 أيام تتمسح';
  static const demoBadge = 'وضع تجريبي';

  // Welcome
  static const welcomeTitle = 'مرحبا بيك في نسمة';
  static const welcomeBody =
      'الشاريو الذكي اللي يهزّ الصابة، يوزنها، وينشرها للشراية.';
  static const iAmFarmer = '👩‍🌾 أنا فلاحة';
  static const iAmFarmerHint = 'نجمع الصابة بالشاريو متاعي وننشرها';
  static const iAmBuyer = '🛒 أنا شاري';
  static const iAmBuyerHint = 'نلوّج على صابة جديدة ونكلّم الفلاحة';

  // Auth
  static const buyerLoginTitle = 'دخول الشاري';
  static const buyerLoginBody = 'ادخل باش تشوف الصابة الجديدة وتكلّم الفلاحة.';
  static const farmerLoginTitle = 'دخول الفلاحة';
  static const farmerLoginBody = 'ادخلي باش تتبّعي الصابة متاعك وتنشريها.';
  static const signIn = 'ادخل';
  static const register = 'حساب جديد';
  static const createAccount = 'اعمل حساب';
  static const haveAccount = 'عندك حساب؟ ادخل';
  static const noAccount = 'ما عندكش حساب؟ اعمل واحد';
  static const email = 'الإيميل';
  static const password = 'كلمة السر';
  static const signOut = 'اخرج';
  static const demoAccountsHint = 'حسابات التجربة: كلمة السر demo1234';

  // Profile fields
  static const firstName = 'الاسم';
  static const lastName = 'اللقب';
  static const phone = 'الهاتف';
  static const address = 'العنوان';
  static const addressHint = 'مثلا: طريق قربة، نابل';
  static const cartId = 'رقم الشاريو';
  static const products = 'الأنواع';
  static const memberSince = 'عضو من';
  static const save = 'سجّل';
  static const saved = '✅ تسجّل';
  static const editInfo = '✏️ بدّل المعلومات';
  static const myProfile = 'الملف متاعي';
  static const farmerRole = 'فلاحة';
  static const buyerRole = 'شاري';

  // Validation
  static const required = 'الخانة هاذي لازمة';
  static const invalidEmail = 'الإيميل موش صحيح';
  static const shortPassword = 'كلمة السر لازمها 6 حروف على الأقل';
  static const invalidPhone = 'رقم الهاتف لازمو 8 أرقام (مثلا 22 345 678)';
  static const invalidCartId = 'رقم الشاريو لازمو يكون كيما NESMA-CART-0142';

  // Onboarding
  static const onboardingTitle = 'نحضّرو الحساب متاعك';
  static const stepProfile = 'المعلومات';
  static const stepProducts = 'الأنواع';
  static const stepCart = 'الشاريو';
  static const next = 'اللي بعدو';
  static const back = 'ارجع';
  static const finish = 'كمّل';
  static const chooseThreeProducts = 'اختاري 3 أنواع للموسم هذا';
  static const chooseThreeProductsBody =
      'كل نوع يتربط بزر من الأزرار الثلاثة اللي على الشاريو.';
  static const searchProduct = '🔍 قلّبي على نوع...';
  static const maxThreeProducts = 'تنجمي تختاري 3 أنواع برك';
  static const needThreeProducts = 'لازم تختاري 3 أنواع بالضبط';
  static const linkCartTitle = 'اربطي الشاريو متاعك';
  static const linkCartBody =
      'رقم الشاريو مكتوب على الشاريو نفسو. ما تنجميش تتربطي كان بالشاريو متاعك.';
  static const buttonMapping = 'أزرار الشاريو';
  static String button(int n) => 'الزر $n';

  // Farmer nav
  static const navHome = 'الرئيسية';
  static const navDaily = 'الصابة اليومية';
  static const navPubs = 'منشوراتي';
  static const navCart = 'الشاريو';
  static const navProfile = 'الملف متاعي';

  // Dashboard
  static String greeting(String name) => 'عسلامة يا $name 👋';
  static const todayHarvest = '🌾 الصابة متاع اليوم';
  static const last7Days = '📅 آخر 7 أيام';
  static const activePubs = '📢 منشورات خدّامة';
  static String productWeek(String p) => '$p · 7 أيام';
  static const dailyChartTitle = 'الصابة في كل نهار (كلغ)';

  // Daily harvest
  static const dailyTitle = 'الصابة اليومية';
  static String dayTotal(String kg) => 'المجموع $kg';
  static const noHarvest = 'ما فما حتى صابة مازال.';
  static const notSynced = 'مازال ما تبعثش';

  // Publications
  static const myPubsTitle = 'منشوراتي';
  static String collectedOn(String date) => 'تجمّعت في $date';
  static String publishedOn(String date) => 'تنشرت في $date';
  static const noPubs = 'ما عندك حتى منشور خدّام توّا.';
  static const labelDetails = 'تفاصيل المنشور';
  static const labelId = 'رقم المنشور';
  static const harvestedAt = 'وقت الجمع';
  static const publishedAt = 'تاريخ النشر';
  static const expiresAt = 'يوفى في';
  static const status = 'الحالة';
  static const statusActive = '🟢 منشور';
  static const statusExpired = '⚪ وفى';

  // Cart
  static const cartTitle = 'الشاريو متاعي';
  static const bluetooth = 'البلوتوث';
  static const bluetoothOn = 'خدّام';
  static const bluetoothOff = 'مسكّر';
  static const cartConnected = 'مربوط';
  static const cartDisconnected = 'موش مربوط';
  static const cartScanning = 'نلوّج على الشاريو...';
  static const cartConnecting = 'نربط...';
  static const scan = '🔍 لوّج على الشاريو';
  static const connect = 'اربط';
  static const disconnect = 'قصّ';
  static const availableCarts = 'الشاريوات اللي قريبة';
  static const noCartsFound =
      'ما لقينا حتى شاريو. قرّب التليفون للشاريو وشعّلو.';
  static const syncStatus = 'المزامنة';
  static const lastSync = 'آخر مزامنة';
  static const never = 'مازال';
  static const synced = '✅ كل شي متزامن';
  static const productsPendingSync = '⏳ الأنواع الجديدة تتبعث كي تربطي الشاريو';
  static const notYourCart = 'هذا موش الشاريو متاعك';
  static const simulatedCart =
      '🧪 شاريو تجريبي: ما فماش بلوتوث، الشاريو هذا افتراضي. أما الحصاد اللي تعملو بيه يتسجّل وينشر بالحق.';
  static const bluetoothNotReady =
      'التطبيق خدّام من غير ربط بالشاريو (NESMA_CART=none).';
  static const realCartHint =
      'شعّلي الشاريو وقرّبي التليفون. أوّل مرّة التليفون يطلب الإذن باش يلقى الأجهزة القريبة: اقبلي.';
  static const turnOnBluetooth = '📶 شعّل البلوتوث';
  static const notAvailable = 'موش متوفّر توّا';
  static const simulatedBluetooth = '🧪 تجريبي (من غير بلوتوث)';
  static const firmware = 'نسخة الشاريو';
  static const currentSession = '🧺 الحصاد اللي قاعد';
  static const liveWeight = 'الميزان توّا';
  static const noProductSelected = 'اختاري نوع من أزرار الشاريو';
  static const noLoadsYet = 'مازال ما توزن شي في الحصاد هذا';
  static const sessionTotal = 'المجموع';
  static const pendingSessions = 'حصادات تستنى في الانترنت';
  static String pendingCount(int n) =>
      n == 1 ? 'حصاد واحد يستنى باش يتنشر' : '$n حصادات تستنى باش يتنشرو';
  static const retryNow = '🔄 عاود جرّب توّا';
  static const publishing = 'نبعثو...';
  static String noticePublished(String kg) =>
      '✅ تسجّل الحصاد ($kg) وتنشرت العلامة';
  static const noticeAlreadyPublished = 'ℹ️ الحصاد هذا تنشر قبل';
  static const noticeWaitingNetwork =
      '📶 الحصاد محفوظ في التليفون، يتنشر وحدو كي يرجع الانترنت';
  static const noticeWrongCart = '⛔ الشاريو هذا موش متاعك، تقصّ الربط';
  static const noticeConnectFailed =
      '⛔ ما نجمناش نربطو بالشاريو. ثبّتي إلّي هو مشعول وقريب وعاودي.';
  static const noticeScanFailed =
      '⛔ ما نجمناش نلوّجو على الشاريو. ثبّتي إلّي البلوتوث مشعول وإلّي عطيتي الإذن للتطبيق.';
  static const noticeEmptySession = 'ℹ️ تكمّل الحصاد من غير حتى وزن';
  static const noticeLinkLost =
      '📴 الشاريو تقصّ. الحصاد يتسجّل فيه ويتبعث كي ترجعي تربطيه';

  // Test cart panel (mock)
  static const mockPanel = '🧪 أزرار الشاريو التجريبي';
  static const mockPanelHint =
      'اضغطي على نوع، زيدي الوزن، وبعد FINISH. ما فما حتى رقم عشوائي.';
  static const mockInRange = 'الشاريو قريب (فمّا ربط)';
  static const mockTare = '⚖️ فرّغ (TARE)';
  static const mockFinish = '✅ FINISH';
  static String mockStored(int n) => 'محفوظ في الكارطة SD: $n';

  // Profile / season
  static const changeSeason = '🌱 بدّل أنواع الموسم';
  static const seasonTitle = 'أنواع الموسم';
  static const seasonBody =
      'الأنواع الجديدة تتبعث للشاريو. الصابة القديمة والمنشورات تبقى بأساميها القدم.';

  // Catalogue
  static const catalogueTitle = 'الكتالوج';
  static const searchCatalogue = '🔍 قلّب باسم النوع ولا الفلاحة...';
  static const allTypes = 'كل الأنواع';
  static const allRegions = 'كل الجهات';
  static String pubCount(int n) => '$n منشور';
  static const noResults = 'ما لقينا حتى منشور على قدّ الفلتر.';
  static const callFarmer = '📞 كلّم الفلاحة';
  static const callFailed = 'ما نجمناش نحلّو تطبيق التليفون';

  // Generic
  static const loading = 'نستنّاو شوية...';
  static const errorGeneric = 'صار مشكل، عاود جرّب';
  static const kg = 'كلغ';
}
