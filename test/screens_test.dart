import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:repair_workshop/app_state.dart';
import 'package:repair_workshop/db.dart';
import 'package:repair_workshop/device.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/samples.dart';
import 'package:repair_workshop/screens/appointments.dart';
import 'package:repair_workshop/screens/clients.dart';
import 'package:repair_workshop/screens/expenses.dart';
import 'package:repair_workshop/screens/home.dart';
import 'package:repair_workshop/screens/invoice.dart';
import 'package:repair_workshop/screens/invoices.dart';
import 'package:repair_workshop/screens/job_form.dart';
import 'package:repair_workshop/screens/jobs.dart';
import 'package:repair_workshop/screens/onboarding.dart';
import 'package:repair_workshop/screens/parties.dart';
import 'package:repair_workshop/screens/products.dart';
import 'package:repair_workshop/screens/purchases.dart';
import 'package:repair_workshop/screens/reports.dart';
import 'package:repair_workshop/screens/sell.dart';
import 'package:repair_workshop/screens/server.dart';
import 'package:repair_workshop/screens/settings.dart';
import 'package:repair_workshop/screens/staff.dart';
import 'package:repair_workshop/screens/gadgets.dart';
import 'package:repair_workshop/screens/units.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party client;
  late Staff driver;
  late Gadget car;
  late Product phone;
  late int unitId;
  late int jobId, readyId, invoiceId;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Fix', packageName: 'repair_workshop', version: '1.0.0', buildNumber: '1', buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await app.set('lang', 'en');
    await app.set('store_name', 'Fast Fix Phone and Computer Service Center');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_staff', '1');
    await addSamplePriceList();
    final me = Staff(name: 'Huda Alharbi', role: 'advisor', commission: 5);
    await Db.saveStaff(me);
    final mech = Staff(name: 'Khalid the technician', role: 'tech', commission: 10);
    await Db.saveStaff(mech);
    driver = Staff(name: 'Sami the driver', role: 'driver');
    await Db.saveStaff(driver);
    await app.set('main_staff_id', '${me.id}');
    client = Party(
      kind: 'C',
      name: 'Al Noor Schools IT Department and Services Company',
      phone: '0500000001',
      crNo: '1010101010',
      vatNo: '300000000000003',
      contact: 'Omar Abdullah Alqahtani',
      address: 'King Fahd Road, Riyadh',
      note: 'Call before any extra work, back up data first',
      discountPct: 10,
    );
    await Db.saveParty(client);
    await Db.topUp(client.id!, 200, 20);
    await Db.saveParty(Party(kind: 'S', name: 'Gulf Mobile Parts'));
    car = Gadget(
        partyId: client.id,
        serial: '356938035643809',
        imei2: '356938035643817',
        type: 'phone',
        brand: 'Samsung',
        model: 'Galaxy S23 Ultra',
        storage: '512 GB',
        color: 'Phantom black',
        passcode: '2580',
        nextServiceDate: DateTime.now().add(const Duration(days: 30)));
    await Db.saveGadget(car);
    final now = DateTime.now();
    Job j({String status = 'received', bool urgent = false}) => Job(
          date: now,
          partyId: client.id,
          gadgetId: car.id,
          battery: 78,
          accessories: const ['case', 'charger', 'sim'],
          dataConsent: true,
          status: status,
          urgent: urgent,
          shelf: 'B3',
          staffId: me.id,
          techId: mech.id,
          promisedAt: now.subtract(const Duration(hours: 1)),
          complaint: 'Screen cracked after a fall, touch does not respond at the bottom and the battery drains fast',
          diagnosis: 'Display and digitizer broken, battery health 78 %',
          inspection: {'display': 'fault', 'touch': 'fault', 'battery': 'fault', 'wifi': 'ok', 'front_camera': 'na'},
          condition: 'Scratch on the back glass',
          items: [
            JobItem(productId: 1, name: 'Screen replacement (labour)', kind: 'labour', qty: 1, price: 80, staffId: mech.id, staffName: mech.name),
            JobItem(name: 'Galaxy S23 Ultra screen (original)', kind: 'part', qty: 1, price: 330, note: 'SCR-S23U', warrantyDays: 90),
            JobItem(name: 'Battery replacement', kind: 'labour', qty: 1, price: 120, approved: false),
          ],
        );
    jobId = await Db.saveJob(j(urgent: true));
    readyId = await Db.saveJob(j(status: 'ready'));
    await Db.saveJob(j(status: 'approval'));
    final ready = (await Db.job(readyId))!;
    invoiceId = await Db.saveSale(Sale(
      date: now,
      partyId: client.id,
      staffId: me.id,
      subtotal: 410,
      tax: 61.5,
      total: 471.5,
      paid: 200,
      method: 'cash',
      jobId: readyId,
      gadgetId: car.id,
      items: [for (final i in ready.approvedItems) i.toSaleItem()],
    ));
    await Db.saveAppointment(Appointment(
        start: now, name: client.name, partyId: client.id, staffId: driver.id, kind: 'delivery', jobId: readyId, gadgetId: car.id, address: 'Olaya'));
    await Db.saveAppointment(
        Appointment(start: now.add(const Duration(hours: 2)), name: 'Mona', kind: 'service', note: 'Laptop cleaning and thermal paste'));
    await Db.savePurchase(
        Purchase(date: now, total: 300, paid: 300, items: [PurchaseItem(name: 'Tempered glass screen protector', qty: 50, cost: 5)]),
        updateCost: false);
    await Db.saveExpense(Expense(date: now, category: 'Electricity', amount: 900));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    cart.setCustomer(client);
    cart.setGadget(car);
    cart.add(Product(id: 1, name: 'Fast charger 25 W USB-C', price: 79, kind: 'accessory'), qty: 2);
    phone = Product(name: 'iPhone 14 128 GB', kind: 'device', brand: 'Apple', price: 2499, cost: 2100, serialized: true, trackStock: true, warrantyDays: 365);
    await Db.saveProduct(phone);
    unitId = await Db.addUnit(StockUnit(productId: phone.id, serial: '490154203237518', color: 'Midnight', cost: 2100));
    await Db.buyUsed(
        seller: client,
        product: Product(name: 'Apple iPhone 12 64 GB (Used)', brand: 'Apple', price: 1350),
        unit: StockUnit(serial: '352111222333444', grade: 'B', battery: 86),
        price: 1000,
        method: 'tradein');
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'check-in': () => JobForm(customer: client, gadget: car),
    'edit check-in': () => JobForm(job: Job(id: jobId, date: DateTime.now(), partyId: client.id, gadgetId: car.id)),
    'jobs': () => const JobsScreen(),
    'ready jobs': () => const JobsScreen(tab: 1),
    'job': () => JobScreen(id: jobId),
    'ready job': () => JobScreen(id: readyId),
    'just opened': () => JobScreen(id: jobId, justOpened: true),
    'gadgets': () => const GadgetsScreen(),
    'service due': () => const GadgetsScreen(dueOnly: true),
    'gadget': () => GadgetScreen(id: car.id!),
    'gadget form': () => GadgetForm(gadget: car),
    'counter sale': () => SellScreen(customer: client, gadget: car),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: invoiceId),
    'just invoiced': () => InvoiceScreen(id: invoiceId, justSold: true, change: 5),
    'invoices': () => const InvoicesScreen(),
    'clients': () => const ClientsScreen(),
    'client': () => ClientScreen(id: client.id!),
    'client form': () => ClientForm(client: client),
    'price list': () => const ProductsScreen(),
    'labour form': () => ProductForm(product: Product(name: 'Motherboard repair', kind: 'labour', hours: 2, warrantyDays: 60)),
    'part form': () => ProductForm(
        product: Product(name: 'iPhone 13 screen (OLED)', kind: 'part', price: 650, trackStock: true, stock: 5, compat: 'iPhone 13')),
    'device form': () => ProductForm(product: phone),
    'imei stock': () => const UnitsScreen(),
    'device units': () => UnitsScreen(product: phone),
    'unit': () => UnitScreen(id: unitId),
    'buy used': () => BuyUsedScreen(seller: client),
    'schedule': () => const AppointmentsScreen(),
    'booking form': () => AppointmentForm(day: DateTime.now(), client: client, kind: 'delivery', jobId: readyId, gadgetId: car.id),
    'purchase form': () => const PurchaseForm(),
    'expenses': () => const ExpensesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: driver),
    'suppliers': () => const PartiesScreen(kind: 'S'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
    'shop server': () => const ServerScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  Future<void> openTabs(WidgetTester tester, Widget screen, int tabs) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: screen));
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    expect(find.byType(Tab), findsNWidgets(tabs));
    for (var tab = 1; tab < tabs; tab++) {
      await tester.ensureVisible(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byType(Tab).at(tab));
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  }

  testWidgets('the customer opens each tab', (tester) => openTabs(tester, ClientScreen(id: client.id!), 5));
  testWidgets('the job board opens each tab', (tester) => openTabs(tester, const JobsScreen(), 3));

  test('every string has English and Arabic', () {
    for (final k in ['js_received', 'insp_display', 'server', 'top_up', 'ready_msg', 'kind_labour', 'buy_used', 'track_msg']) {
      expect(app.tIn('en', k), isNot(k));
      expect(app.tIn('ar', k), isNot(app.tIn('en', k)));
    }
  });
}
