// Store and website screenshots: fills a demo workshop and opens the main
// screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:repair_workshop/app_state.dart';
import 'package:repair_workshop/db.dart';
import 'package:repair_workshop/device.dart';
import 'package:repair_workshop/main.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/workshop.dart';
import 'package:repair_workshop/samples.dart';
import 'package:repair_workshop/screens/job_form.dart';
import 'package:repair_workshop/screens/jobs.dart';
import 'package:repair_workshop/screens/appointments.dart';
import 'package:repair_workshop/screens/gadgets.dart';
import 'package:repair_workshop/screens/products.dart';
import 'package:repair_workshop/screens/reports.dart';
import 'package:repair_workshop/screens/sell.dart';
import 'package:repair_workshop/screens/units.dart';
import 'package:repair_workshop/update_check.dart';
import 'package:path_provider/path_provider.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');
final ar = lang == 'ar';
String s(String en, String a) => ar ? a : en;

late int jobShown;
late int deviceShown;

Future<void> seed() async {
  await app.set('lang', lang);
  await app.set('store_name', s('Fast Fix Phones & Computers', 'فاست فيكس لصيانة الجوالات والكمبيوتر'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('tax_mode', 'exclusive');
  await app.set('tax_rate', '15');
  await app.set('sound', '0');
  await app.set('multi_staff', '1');
  await app.set('labour_rate', '120');
  await addSamplePriceList();
  final products = await Db.products();
  Product p(String en, String a) => products.firstWhere((x) => x.name == s(en, a));

  final me = Staff(name: s('Huda Al-Harbi', 'هدى الحربي'), role: 'advisor');
  final driver = Staff(name: s('Sami Ahmed', 'سامي أحمد'), role: 'driver');
  final khalid = Staff(name: s('Khalid Saeed', 'خالد سعيد'), role: 'tech', commission: 10);
  final rafiq = Staff(name: s('Rafiq Islam', 'رفيق إسلام'), role: 'board', commission: 10);
  final yousef = Staff(name: s('Yousef Ali', 'يوسف علي'), role: 'software', commission: 10);
  for (final st in [me, driver, khalid, rafiq, yousef]) {
    await Db.saveStaff(st);
  }
  await app.set('main_staff_id', '${me.id}');

  final clients = <Party>[];
  for (final (name, phone) in [
    (s('Omar Al-Qahtani', 'عمر القحطاني'), '0551234567'),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), '0559876543'),
    (s('Al Noor Schools IT', 'مدارس النور - قسم التقنية'), '0503344556'),
    (s('Khalid Al-Shehri', 'خالد الشهري'), '0541122334'),
    (s('Noura Al-Otaibi', 'نورة العتيبي'), '0567788990'),
  ]) {
    final c = Party(kind: 'C', name: name, phone: phone);
    await Db.saveParty(c);
    clients.add(c);
  }
  await Db.topUp(clients[2].id!, 2000, 200);
  await Db.saveParty(Party(kind: 'S', name: s('Gulf Mobile Parts', 'الخليج لقطع غيار الجوالات')));

  final devices = <Gadget>[];
  for (final (c, type, serial, brand, model, storage, color) in [
    (0, 'phone', '356938035643809', 'Apple', 'iPhone 13', '128 GB', s('Blue', 'أزرق')),
    (1, 'phone', '490154203237518', 'Samsung', 'Galaxy S22', '256 GB', s('Green', 'أخضر')),
    (2, 'laptop', 'PF3XK2LM', 'Lenovo', 'ThinkPad T14', '512 GB', s('Black', 'أسود')),
    (3, 'tablet', '353456789012348', 'Apple', 'iPad Air', '64 GB', s('Grey', 'رمادي')),
    (4, 'phone', '359876543210983', 'Xiaomi', 'Redmi Note 12', '128 GB', s('White', 'أبيض')),
    (2, 'desktop', 'CZC1234XYZ', 'HP', 'ProDesk 400', '1 TB', s('Black', 'أسود')),
  ]) {
    final v = Gadget(
        partyId: clients[c].id, type: type, serial: serial, brand: brand, model: model, storage: storage, color: color);
    await Db.saveGadget(v);
    devices.add(v);
  }
  // A desktop due for its cleaning, for the reminder list.
  devices[5].nextServiceDate = DateTime.now().subtract(const Duration(days: 3));
  await Db.saveGadget(devices[5]);

  final now = DateTime.now();
  JobItem line(Product pr, {Staff? by, bool ok = true}) => lineFrom(pr, staff: by)..approved = ok;
  final jobs = [
    (0, 'approval', true, s('Cracked screen, touch not working at the bottom', 'الشاشة مكسورة واللمس لا يعمل في الأسفل'),
        s('Display and digitizer broken, battery health 78 %', 'الشاشة واللمس تالفان، صحة البطارية 78٪'), [
      line(p('iPhone 13 screen (OLED)', 'شاشة آيفون 13 (أوليد)')),
      line(p('Screen replacement (labour)', 'تغيير شاشة (أجرة)'), by: khalid),
      line(p('Tempered glass screen protector', 'لاصقة حماية زجاج')),
      line(p('Silicone case', 'كفر سيليكون')),
    ]),
    (1, 'diagnosis', false, s('Battery drains fast and gets hot', 'البطارية تفرغ بسرعة وتسخن'), null, <JobItem>[]),
    (2, 'repair', false, s('Slow and overheating, fan noise', 'بطيء ويسخن وصوت المروحة عالي'),
        s('Dust in the fan, old hard drive', 'غبار في المروحة والهارد قديم'), [
      line(p('Laptop cleaning and thermal paste', 'تنظيف لابتوب وتغيير معجون حراري'), by: khalid),
      line(p('SSD 512 GB NVMe', 'هارد SSD 512 جيجا NVMe')),
      line(p('SSD or RAM upgrade (labour)', 'ترقية SSD أو رام (أجرة)'), by: khalid),
      line(p('Windows install with drivers', 'تثبيت ويندوز مع التعريفات'), by: yousef),
    ]),
    (3, 'parts', false, s('Not charging', 'لا يشحن'), s('Charging port worn, charging IC damaged', 'منفذ الشحن تالف وآيسي الشحن متضرر'), [
      line(p('Lightning charging port flex', 'فليكس منفذ شحن لايتنينغ')),
      line(p('Charging IC replacement', 'تغيير آيسي الشحن'), by: rafiq),
      line(p('Data backup and transfer', 'نسخ ونقل البيانات'), ok: false),
    ]),
    (4, 'ready', false, s('Phone stuck on the logo', 'الجوال معلق على الشعار'), null, [
      line(p('Software update and flashing', 'تحديث وتفليش النظام'), by: yousef),
      line(p('Tempered glass screen protector', 'لاصقة حماية زجاج')),
    ]),
    (5, 'received', true, s('Does not turn on', 'لا يعمل'), null, <JobItem>[]),
  ];
  for (final (i, (dev, status, urgent, complaint, diagnosis, items)) in jobs.indexed) {
    final v = devices[dev];
    final points = inspectionPointsFor(v.type);
    final j = Job(
      date: now.subtract(Duration(hours: 26 - i * 4)),
      partyId: v.partyId,
      gadgetId: v.id,
      battery: 70 + i * 4,
      accessories: i.isEven ? const ['case', 'sim'] : const ['charger'],
      dataConsent: true,
      status: status,
      urgent: urgent,
      shelf: s('B${i % 3 + 1}', 'ب${i % 3 + 1}'),
      staffId: me.id,
      techId: i.isEven ? khalid.id : rafiq.id,
      promisedAt: now.add(Duration(hours: urgent ? 3 : 6 + i * 4)),
      complaint: complaint,
      diagnosis: diagnosis,
      condition: i == 0 ? s('Small dent on the frame', 'خدش بسيط في الإطار') : null,
      inspection: {
        for (final pt in points) pt: 'ok',
        if (i == 0) 'display': 'fault',
        if (i == 0) 'touch': 'fault',
        if (i == 3) 'charging': 'fault',
        if (points.contains('front_camera')) 'front_camera': 'na',
      },
      items: items,
    );
    await Db.saveJob(j);
    if (status == 'repair' || status == 'parts' || status == 'ready') {
      await Db.setJob(j.id!, {'approved_at': now.subtract(const Duration(hours: 3)).toIso8601String()});
    }
    if (i == 0) jobShown = j.id!;
    if (status == 'ready') {
      final (tax, total) = app.applyTax(j.approvedTotal);
      await Db.saveSale(Sale(
        date: now.subtract(const Duration(hours: 1)),
        partyId: v.partyId,
        staffId: me.id,
        subtotal: j.approvedTotal,
        tax: tax,
        total: total,
        paid: total,
        method: 'card',
        jobId: j.id,
        gadgetId: v.id,
        items: [for (final it in j.approvedItems) it.toSaleItem()],
      ));
    }
  }
  deviceShown = devices[0].id!;

  // Phones for sale by IMEI: new from the supplier and used, bought from customers.
  final a15 = Product(
      name: s('Samsung Galaxy A15 128 GB', 'سامسونج جالكسي A15 128 جيجا'),
      category: s('Phones', 'الجوالات'),
      kind: 'device',
      brand: 'Samsung',
      price: 699,
      cost: 560,
      serialized: true,
      trackStock: true,
      warrantyDays: 365);
  await Db.saveProduct(a15);
  for (final imei in ['352111222333444', '357000111222336', '860123456789014']) {
    await Db.addUnit(StockUnit(productId: a15.id, serial: imei, color: s('Black', 'أسود'), cost: 560));
  }
  await Db.buyUsed(
      seller: clients[3],
      product: Product(name: s('Apple iPhone 12 64 GB (Used)', 'آيفون 12 64 جيجا (مستعمل)'), brand: 'Apple', price: 1350),
      unit: StockUnit(serial: '354444555666777', grade: 'B', battery: 86, color: s('Black', 'أسود')),
      price: 1000,
      method: 'tradein');

  final day = DateTime(now.year, now.month, now.day);
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 9)), name: clients[1].name, partyId: clients[1].id, gadgetId: devices[1].id,
      staffId: me.id, kind: 'service', note: s('Battery check', 'فحص البطارية')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 11, minutes: 30)), name: clients[2].name, partyId: clients[2].id,
      gadgetId: devices[5].id, staffId: driver.id, kind: 'pickup', address: s('Olaya, Riyadh', 'العليا، الرياض')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 16)), name: clients[4].name, partyId: clients[4].id, gadgetId: devices[4].id,
      staffId: driver.id, kind: 'delivery', address: s('Hittin, Riyadh', 'حطين، الرياض')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 18)), name: clients[3].name, partyId: clients[3].id, gadgetId: devices[3].id,
      staffId: me.id, kind: 'service', note: s('Screen replacement', 'تغيير شاشة')));
  await Db.saveExpense(Expense(date: now.subtract(const Duration(days: 1)), category: s('Rent', 'إيجار'), amount: 6000));
  await app.set('onboarded', '1');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await seed();

    await t.pumpWidget(const QuantumFixApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<void> push(Widget w) async {
      navKey.currentState?.push(MaterialPageRoute(builder: (_) => w));
      await settle();
    }

    await shot('home');
    await push(const JobsScreen());
    await shot('jobs');
    await home();
    await push(JobScreen(id: jobShown));
    await shot('job');
    await home();
    final device = await Db.gadget(deviceShown);
    final owner = await Db.party(device!.partyId!);
    await push(JobForm(customer: owner, gadget: device));
    await shot('check_in');
    await home();
    await push(GadgetScreen(id: deviceShown));
    await shot('gadget');
    await home();
    await push(const UnitsScreen());
    await shot('imei_stock');
    await home();
    await push(const BuyUsedScreen());
    await shot('buy_used');
    await home();
    await push(SellScreen(customer: owner));
    await shot('counter_sale');
    await home();
    await push(const AppointmentsScreen());
    await shot('schedule');
    await home();
    await push(const ProductsScreen());
    await shot('price_list');
    await home();
    await push(const ReportsScreen());
    await shot('reports');
    await home();
  });
}
