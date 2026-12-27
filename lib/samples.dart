import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A phone and computer workshop's usual price list, in the app's language:
/// repairs with their warranty, spare parts and accessories in stock, and
/// other charges. Prices are a starting point for a shop in Saudi riyals.
Future<void> addSamplePriceList() async {
  final ar = app.rtl;
  String s(String en, String a) => ar ? a : en;
  final phone = s('Phone repairs', 'صيانة الجوالات');
  final laptop = s('Laptop & PC repairs', 'صيانة اللابتوب والكمبيوتر');
  final software = s('Software', 'البرامج');
  final board = s('Board repairs', 'صيانة البوردة');
  final screens = s('Screens', 'الشاشات');
  final batteries = s('Batteries', 'البطاريات');
  final smallParts = s('Small parts', 'قطع صغيرة');
  final pcParts = s('PC parts', 'قطع الكمبيوتر');
  final chargers = s('Chargers & cables', 'الشواحن والكيابل');
  final cases = s('Cases & protection', 'الكفرات والحماية');
  final audio = s('Audio', 'السماعات');
  final other = s('Other charges', 'رسوم أخرى');

  // Repairs: (name, category, price by the job (0 = hours × rate), hours, warranty days)
  final repairs = [
    (s('Check and diagnosis', 'فحص وتشخيص'), phone, 30.0, 0.0, 0),
    (s('Screen replacement (labour)', 'تغيير شاشة (أجرة)'), phone, 80.0, 0.0, 90),
    (s('Battery replacement (labour)', 'تغيير بطارية (أجرة)'), phone, 50.0, 0.0, 90),
    (s('Charging port replacement', 'تغيير منفذ الشحن'), phone, 90.0, 0.0, 90),
    (s('Back glass replacement', 'تغيير الزجاج الخلفي'), phone, 150.0, 0.0, 30),
    (s('Camera replacement (labour)', 'تغيير كاميرا (أجرة)'), phone, 80.0, 0.0, 90),
    (s('Speaker or microphone repair', 'إصلاح السماعة أو المايك'), phone, 70.0, 0.0, 60),
    (s('Liquid damage cleaning', 'معالجة دخول سوائل'), phone, 150.0, 0.0, 0),
    (s('Motherboard repair (micro-soldering)', 'إصلاح البوردة (لحام دقيق)'), board, 0.0, 2.0, 60),
    (s('Charging IC replacement', 'تغيير آيسي الشحن'), board, 220.0, 0.0, 60),
    (s('Software update and flashing', 'تحديث وتفليش النظام'), software, 60.0, 0.0, 14),
    (s('Data backup and transfer', 'نسخ ونقل البيانات'), software, 50.0, 0.0, 0),
    (s('Data recovery', 'استعادة البيانات'), software, 0.0, 1.5, 0),
    (s('Windows install with drivers', 'تثبيت ويندوز مع التعريفات'), software, 100.0, 0.0, 30),
    (s('Virus and malware removal', 'إزالة الفيروسات'), software, 80.0, 0.0, 14),
    (s('Laptop cleaning and thermal paste', 'تنظيف لابتوب وتغيير معجون حراري'), laptop, 120.0, 0.0, 30),
    (s('Laptop screen replacement (labour)', 'تغيير شاشة لابتوب (أجرة)'), laptop, 100.0, 0.0, 90),
    (s('Laptop keyboard replacement (labour)', 'تغيير كيبورد لابتوب (أجرة)'), laptop, 80.0, 0.0, 90),
    (s('Laptop hinge repair', 'إصلاح مفصلات اللابتوب'), laptop, 150.0, 0.0, 60),
    (s('SSD or RAM upgrade (labour)', 'ترقية SSD أو رام (أجرة)'), laptop, 50.0, 0.0, 30),
    (s('Desktop build and setup', 'تجميع وتجهيز كمبيوتر مكتبي'), laptop, 0.0, 2.0, 30),
  ];
  for (final r in repairs) {
    await Db.saveProduct(
        Product(name: r.$1, category: r.$2, kind: 'labour', price: r.$3, hours: r.$4, warrantyDays: r.$5));
  }

  // Parts and accessories in stock: (name, category, kind, code, brand,
  // fits, price, cost, stock, warranty days)
  final stocked = [
    (s('iPhone 13 screen (OLED)', 'شاشة آيفون 13 (أوليد)'), screens, 'part', 'SCR-IP13', 'Apple', 'iPhone 13', 650.0, 420.0, 4.0, 90),
    (s('iPhone 11 screen (LCD)', 'شاشة آيفون 11 (LCD)'), screens, 'part', 'SCR-IP11', 'Apple', 'iPhone 11', 280.0, 160.0, 6.0, 90),
    (s('Galaxy A54 screen', 'شاشة جالكسي A54'), screens, 'part', 'SCR-A54', 'Samsung', 'Galaxy A54', 420.0, 270.0, 3.0, 90),
    (s('iPhone 12 battery', 'بطارية آيفون 12'), batteries, 'part', 'BAT-IP12', 'Apple', 'iPhone 12, iPhone 12 Pro', 180.0, 95.0, 8.0, 180),
    (s('Galaxy S22 battery', 'بطارية جالكسي S22'), batteries, 'part', 'BAT-S22', 'Samsung', 'Galaxy S22', 160.0, 85.0, 5.0, 180),
    (s('Laptop battery 4-cell', 'بطارية لابتوب 4 خلايا'), batteries, 'part', 'BAT-LT4', 'HP', 'HP ProBook 450 G8', 320.0, 190.0, 3.0, 180),
    (s('USB-C charging port flex', 'فليكس منفذ شحن USB-C'), smallParts, 'part', 'PORT-USBC', 'Samsung', 'Galaxy A series', 60.0, 25.0, 10.0, 90),
    (s('Lightning charging port flex', 'فليكس منفذ شحن لايتنينغ'), smallParts, 'part', 'PORT-LTN', 'Apple', 'iPhone 11 to 14', 90.0, 40.0, 10.0, 90),
    (s('SSD 512 GB NVMe', 'هارد SSD 512 جيجا NVMe'), pcParts, 'part', 'SSD-512', 'Samsung', null, 260.0, 185.0, 6.0, 365),
    (s('RAM 16 GB DDR4 laptop', 'رام 16 جيجا DDR4 لابتوب'), pcParts, 'part', 'RAM-16D4', 'Kingston', null, 210.0, 150.0, 6.0, 365),
    (s('Fast charger 25 W USB-C', 'شاحن سريع 25 واط USB-C'), chargers, 'accessory', '8806094', 'Samsung', null, 79.0, 45.0, 20.0, 180),
    (s('USB-C to Lightning cable 1 m', 'كيبل USB-C إلى لايتنينغ 1 م'), chargers, 'accessory', '1942531', 'Anker', null, 49.0, 22.0, 30.0, 180),
    (s('Tempered glass screen protector', 'لاصقة حماية زجاج'), cases, 'accessory', 'GLS-UNI', null, null, 25.0, 5.0, 100.0, 0),
    (s('Silicone case', 'كفر سيليكون'), cases, 'accessory', 'CASE-SIL', null, null, 45.0, 15.0, 40.0, 0),
    (s('Wireless earbuds', 'سماعات لاسلكية'), audio, 'accessory', '6941812', 'Xiaomi', null, 149.0, 95.0, 10.0, 365),
  ];
  for (final p in stocked) {
    await Db.saveProduct(Product(
      name: p.$1,
      category: p.$2,
      kind: p.$3,
      barcode: p.$4,
      brand: p.$5,
      compat: p.$6,
      price: p.$7,
      cost: p.$8,
      stock: p.$9,
      lowStock: 2,
      trackStock: true,
      warrantyDays: p.$10,
    ));
  }
  for (final o in [
    (s('Express repair (same day)', 'صيانة مستعجلة (نفس اليوم)'), 50.0),
    (s('Pickup and delivery', 'استلام وتوصيل'), 30.0),
    (s('Storage after 30 days (per week)', 'تخزين بعد 30 يوم (أسبوعياً)'), 10.0),
  ]) {
    await Db.saveProduct(Product(name: o.$1, category: other, kind: 'other', price: o.$2));
  }
  await Db.saveParty(Party(kind: 'S', name: s('Mobile spare parts trading (sample)', 'شركة قطع غيار الجوالات (مثال)')));
}
