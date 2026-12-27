import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:repair_workshop/app_state.dart';
import 'package:repair_workshop/db.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/print_docs.dart';
import 'package:repair_workshop/receipt.dart';
import 'package:repair_workshop/samples.dart';
import 'package:repair_workshop/screens/sell.dart';
import 'package:repair_workshop/server/track_page.dart';
import 'package:repair_workshop/workshop.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A phone's visit on a real SQLite file: intake, the quote and its
/// approval (at the counter and from the customer's phone), the invoice
/// from the job card, payment, hand-over and warranty; devices sold by IMEI,
/// used devices bought from customers, prepaid credit, the board and
/// cancelling.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Party huda;
  late Gadget iphone;

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('repair');
    Db.overridePath = '${dir.path}/repair.db';
    await app.load();
    await app.set('lang', 'en');
    await app.set('sound', '0');
    await app.set('labour_rate', '120');
    await addSamplePriceList();
    huda = Party(kind: 'C', name: 'Huda Saleh', phone: '0551234567', address: 'Al Malqa');
    await Db.saveParty(huda);
    iphone = Gadget(
        partyId: huda.id,
        serial: '356938035643809',
        type: 'phone',
        brand: 'Apple',
        model: 'iPhone 13',
        storage: '128 GB',
        color: 'Blue',
        passcode: '1234');
    await Db.saveGadget(iphone);
  });

  Future<Party> customer() async => (await Db.party(huda.id!))!;

  Future<Product> item(String name) async => (await Db.products(q: name)).first;

  /// A device taken in with a complaint and its tests.
  Future<Job> checkIn({DateTime? promised, Gadget? device}) async {
    final v = device ?? iphone;
    final j = Job(
      date: DateTime.now(),
      partyId: v.partyId,
      gadgetId: v.id,
      battery: 81,
      complaint: 'Broken screen',
      inspection: {'display': 'fault', 'touch': 'fault', 'battery': 'ok', 'front_camera': 'na'},
      accessories: ['case', 'sim'],
      condition: 'Cracked glass, small dent on the frame',
      dataConsent: true,
      promisedAt: promised ?? promisedAt(DateTime.now()),
      shelf: 'B3',
    );
    await Db.saveJob(j);
    return (await Db.job(j.id))!;
  }

  test('IMEIs are checked and serials compared however they are typed', () {
    expect(validImei('356938035643809'), isTrue);
    expect(validImei('3569 3803-5643809'), isTrue);
    expect(validImei('356938035643801'), isFalse);
    expect(validImei('12345'), isFalse);
    expect(Gadget.serialKey('c02x-1234/ab'), 'C02X1234AB');
    expect(warrantyText(90), '3 months');
    expect(warrantyText(365), '1 year');
    expect(warrantyText(14), '14 days');
    expect(warrantyText(0), '');
  });

  test('the tests asked at intake follow the kind of device', () {
    expect(inspectionPointsFor('phone'), containsAll(['display', 'touch', 'battery']));
    final laptop = inspectionPointsFor('laptop');
    expect(laptop, contains('keyboard'));
    expect(laptop.length, lessThan(inspectionPoints.length));
    for (final t in Gadget.types) {
      expect(inspectionPointsFor(t).every(inspectionPoints.contains), isTrue, reason: t);
    }
  });

  test('the sample price list has repairs, parts and accessories in stock, and other charges', () async {
    final all = await Db.products();
    expect(all.where((p) => p.isLabour).length, greaterThan(15));
    final parts = await Db.products(kind: 'part');
    expect(parts.every((p) => p.trackStock && (p.barcode ?? '').isNotEmpty), isTrue);
    expect((await Db.products(kind: 'accessory')).length, 5);
    expect((await Db.products(kind: 'other')).length, 3);
    expect(await Db.categories(), contains('Screens'));
    // Repairs by the hour are priced at the shop's hourly rate.
    final board = await item('Motherboard repair');
    expect(board.price, 0);
    expect(labourPrice(board), 240);
    final line = lineFrom(board);
    expect(line.qty, 2, reason: 'two hours');
    expect(line.price, 120);
    expect(line.warrantyDays, 60);
    // Found by code, brand and the models a part fits.
    expect((await Db.products(q: 'SCR-IP13')).single.name, 'iPhone 13 screen (OLED)');
    expect((await item('iPhone 12 battery')).compat, contains('iPhone 12 Pro'));
  });

  test('a device is found by its IMEI, model or owner', () async {
    expect((await Db.gadgetBySerial('35693803 5643809'))?.id, iphone.id);
    expect(await Db.gadgetBySerial('356938035643809', except: iphone.id), isNull);
    expect((await Db.gadgets(q: '643809')).single.id, iphone.id);
    expect((await Db.gadgets(q: 'iPhone 13')).single.id, iphone.id);
    expect((await Db.gadgets(q: 'Huda')).single.id, iphone.id);
    final v = (await Db.gadget(iphone.id))!;
    expect(v.title, 'Apple iPhone 13 128 GB');
    expect(v.hasImei, isTrue);
    expect(v.passcode, '1234');
  });

  test('a repair: intake, quote, approval, invoice, payment and hand-over', () async {
    final screen = await item('iPhone 13 screen (OLED)');
    final stock = screen.stock;
    var j = await checkIn();
    expect(j.status, 'received');
    expect(j.serial, '356938035643809');
    expect(j.gadgetTitle, 'Apple iPhone 13 128 GB');
    expect(j.gadgetType, 'phone');
    expect(j.findings, ['display', 'touch']);
    expect(j.accessories, ['case', 'sim']);
    expect(j.battery, 81);
    expect(j.dataConsent, isTrue);
    expect(j.shelf, 'B3');
    expect(j.trackCode, hasLength(8));

    // Diagnosis and the quote.
    await Db.setJobStatus(j.id!, 'diagnosis');
    j = (await Db.job(j.id))!;
    j.diagnosis = 'Screen and digitizer broken';
    j.items.addAll([
      lineFrom(screen),
      lineFrom(await item('Screen replacement (labour)')),
      lineFrom(await item('Tempered glass')),
    ]);
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'approval');
    j = (await Db.job(j.id))!;
    expect(j.items.length, 3);
    expect(j.estimate, 650 + 80 + 25);
    expect(j.nextStatus, 'repair');

    // The customer says no to the screen protector.
    j.items.last.approved = false;
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'repair');
    j = (await Db.job(j.id))!;
    expect(j.approvedAt, isNotNull);
    expect(j.approvedTotal, 730);
    expect(j.partsTotal, 650);
    expect(j.labourTotal, 80);
    expect(j.hasDeclined, isTrue);

    await Db.setJobStatus(j.id!, 'parts');
    expect((await Db.job(j.id))!.nextStatus, 'repair');
    await Db.setJobStatus(j.id!, 'ready');
    j = (await Db.job(j.id))!;
    expect(j.readyAt, isNotNull);

    // The invoice: the approved lines only, part paid now.
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final cart = Cart()
      ..setCustomer(await customer())
      ..fromJob(j);
    expect(cart.lines.length, 2);
    expect(cart.total, r2(730 * 1.15));
    final id = await Db.saveSale(Sale(
      date: DateTime.now(),
      partyId: huda.id,
      subtotal: cart.subtotal,
      tax: cart.tax,
      total: cart.total,
      paid: 500,
      method: 'cash',
      items: cart.items(),
      jobId: j.id,
      gadgetId: j.gadgetId,
    ));
    j = (await Db.job(j.id))!;
    expect(j.saleId, id);
    final s = (await Db.sale(id))!;
    expect(s.serial, '356938035643809');
    expect(s.gadgetTitle, 'Apple iPhone 13 128 GB');
    expect(s.items.first.warrantyDays, 90);
    expect((await customer()).balance, r2(s.total - 500));
    expect((await item('iPhone 13 screen (OLED)')).stock, stock - 1, reason: 'parts leave stock');
    expect(await Db.voidJob(j.id!), isFalse, reason: 'an invoiced job card stays');

    await Db.payInvoice(id, 1000, 'card');
    expect((await Db.sale(id))!.due, 0);
    expect((await customer()).balance, 0);
    await Db.setJob(j.id!, {'next_date': DateTime(2027, 6, 1).toIso8601String()});
    await Db.setJobStatus(j.id!, 'delivered');
    j = (await Db.job(j.id))!;
    expect(j.open, isFalse);
    final v = (await Db.gadget(iphone.id))!;
    expect(v.nextServiceDate, DateTime(2027, 6, 1));
    expect(v.serviceDue(DateTime(2027, 1, 1)), isFalse);
    expect(v.serviceDue(DateTime(2027, 6, 2)), isTrue);
    await app.set('tax_mode', 'none');

    // Its history and warranty: 90 days on the screen.
    expect((await Db.jobs(gadgetId: iphone.id)).map((x) => x.id), contains(j.id));
    final w = await Db.warrantyLines(iphone.id!);
    expect(w.map((x) => x.$1.name), contains('iPhone 13 screen (OLED)'));
    expect(w.first.$3.difference(w.first.$2).inDays, inInclusiveRange(89, 90));
    expect(await Db.warrantyLines(iphone.id!, now: DateTime.now().add(const Duration(days: 100))), isEmpty);
  });

  test('the customer answers the quote from the status page', () async {
    var j = await checkIn();
    j.items.addAll([
      lineFrom(await item('Battery replacement (labour)')),
      lineFrom(await item('iPhone 12 battery')),
      lineFrom(await item('Silicone case')),
    ]);
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'approval');
    j = (await Db.job(j.id))!;
    var page = await TrackPage.data(j);
    expect(page['canAnswer'], isTrue);
    expect(page['serial'], '…3809', reason: 'only the last digits');
    expect(page['name'], 'Huda');
    expect((page['items'] as List).length, 3);
    expect(TrackPage.page(lang: 'ar', code: j.trackCode!), contains('rtl'));

    expect((await Db.jobByTrack(j.trackCode!.toLowerCase()))?.id, j.id);
    expect((await Db.jobByCode(j.trackCode!))?.id, j.id);
    final keep = {j.items[0].id!, j.items[1].id!};
    expect(await Db.answerQuote(j.id!, keep), isTrue);
    j = (await Db.job(j.id))!;
    expect(j.status, 'repair');
    expect(j.approvedAt, isNotNull);
    expect(j.items.where((i) => i.approved).length, 2);
    expect(await Db.answerQuote(j.id!, {}), isFalse, reason: 'answered once');
    page = await TrackPage.data(j);
    expect(page['canAnswer'], isFalse);
    expect(page['answered'], isTrue);
    await Db.voidJob(j.id!);
  });

  test('a device that can\'t be repaired goes back with the check fee', () async {
    final j = await checkIn();
    j.items.add(lineFrom(await item('Motherboard repair')));
    for (final it in j.items) {
      it.approved = false;
    }
    j
      ..items.add(JobItem(name: 'Check fee', kind: 'labour', price: 30))
      ..unrepairable = true;
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'ready');
    final back = (await Db.job(j.id))!;
    expect(back.unrepairable, isTrue);
    expect(back.approvedTotal, 30);
    expect(jobMessage(back, key: 'unrepairable_msg', due: 30), contains("can't be repaired"));
    await Db.voidJob(j.id!);
  });

  test('a comeback under warranty is billed at no charge', () async {
    final j = await checkIn();
    j.warrantyOf = 0;
    j.items.add(lineFrom(await item('Screen replacement (labour)')));
    await Db.saveJob(j);
    final back = (await Db.job(j.id))!;
    expect(back.warranty, isTrue);
    final cart = Cart()..fromJob(back);
    expect(cart.total, 0);
    await Db.voidJob(j.id!);
  });

  test('phones bought from a supplier are sold by IMEI, and come back on a void', () async {
    final phone = Product(
        name: 'Galaxy A15 128 GB',
        kind: 'device',
        brand: 'Samsung',
        price: 699,
        cost: 560,
        serialized: true,
        trackStock: true,
        warrantyDays: 365);
    await Db.saveProduct(phone);
    final supplier = Party(kind: 'S', name: 'Mobile distributor');
    await Db.saveParty(supplier);
    await Db.savePurchase(Purchase(
      date: DateTime.now(),
      partyId: supplier.id,
      total: 1120,
      paid: 1120,
      items: [
        PurchaseItem(
            productId: phone.id, name: phone.name, qty: 2, cost: 560, serials: ['353456789012348', '359876543210983']),
      ],
    ));
    expect((await item('Galaxy A15')).stock, 2);
    final units = await Db.units(productId: phone.id, status: 'stock');
    expect(units.length, 2);
    expect(units.every((u) => u.partyId == supplier.id && u.source == 'purchase'), isTrue);

    // Scanning the IMEI at the counter finds that very phone.
    final u = (await Db.unitBySerial('3534 5678 9012 348', status: 'stock'))!;
    final cart = Cart()..setCustomer(await customer());
    expect(cart.addUnit(phone, u), isTrue);
    expect(cart.addUnit(phone, u), isFalse, reason: 'one phone, one line');
    cart.setQty(cart.lines.single, 5);
    expect(cart.lines.single.qty, 1, reason: 'a phone is one unit');
    final id = await Db.saveSale(Sale(
        date: DateTime.now(),
        partyId: huda.id,
        subtotal: cart.subtotal,
        total: cart.total,
        paid: cart.total,
        items: cart.items()));
    final sold = (await Db.unit(u.id))!;
    expect(sold.status, 'sold');
    expect(sold.saleId, id);
    expect((await item('Galaxy A15')).stock, 1);
    final line = (await Db.unitSaleLine(u.id!))!;
    expect(line.$1.warrantyDays, 365);
    final (stock, repairs) = await Db.lookupSerial('9012348');
    expect(stock.single.id, u.id);
    expect(repairs, isEmpty);

    await Db.voidSale(id);
    expect((await Db.unit(u.id))!.status, 'stock');
    expect((await item('Galaxy A15')).stock, 2);
  });

  test('a used phone bought from a customer goes into stock, paid as credit', () async {
    final seller = Party(kind: 'C', name: 'Omar', phone: '0559876543', idNo: '1012345678');
    final product = Product(name: 'Apple iPhone 12 64 GB (Used)', brand: 'Apple', price: 1350);
    final unit = await Db.buyUsed(
      seller: seller,
      product: product,
      unit: StockUnit(serial: '352111222333444', grade: 'B', battery: 86, color: 'Black'),
      price: 1000,
      method: 'tradein',
    );
    expect(unit.id, isNotNull);
    expect(unit.condition, 'used');
    expect(unit.source, 'tradein');
    final p = (await Db.products(q: 'iPhone 12 64 GB')).single;
    expect(p.isDevice, isTrue);
    expect(p.serialized, isTrue);
    expect(p.used, isTrue);
    expect(p.stock, 1);
    final o = (await Db.party(seller.id!))!;
    expect(o.credit, 1000, reason: 'a trade-in is credit for the next purchase');
    expect(o.idNo, '1012345678');
    final day = DateTime.now();
    final purchases = await Db.purchases(DateTime(2000), day.add(const Duration(days: 1)));
    expect(purchases.any((x) => x.partyId == seller.id && x.total == 1000), isTrue);
    final ledger = await Db.partyLedger(o);
    expect(ledger.where((r) => r['type'] == 'tradein').length, 1);
    final pdf = await buyReceiptPdf(seller: o, product: p, unit: unit, price: 1000, method: 'tradein');
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
  });

  test('cancelling an invoice frees its job card', () async {
    final j = await checkIn();
    j.items.add(JobItem(name: 'Check and diagnosis', kind: 'labour', price: 30));
    await Db.saveJob(j);
    final id = await Db.saveSale(Sale(
        date: DateTime.now(),
        partyId: huda.id,
        subtotal: 30,
        total: 30,
        paid: 0,
        method: 'credit',
        items: [for (final i in j.items) i.toSaleItem()],
        jobId: j.id,
        gadgetId: j.gadgetId));
    expect((await customer()).balance, 30);
    await Db.voidSale(id);
    expect((await customer()).balance, 0);
    expect((await Db.job(j.id))!.saleId, isNull);
    expect(await Db.voidJob(j.id!), isTrue);
    expect((await Db.job(j.id))!.voided, isTrue);
  });

  test('prepaid credit pays invoices and the bonus is credit too', () async {
    await Db.topUp(huda.id!, 100, 20);
    expect((await customer()).credit, 120);
    Sale sale(double total, {double paid = 0, String method = 'credit'}) => Sale(
        date: DateTime.now(),
        partyId: huda.id,
        subtotal: total,
        total: total,
        paid: paid,
        method: method,
        items: [SaleItem(name: 'Software update', qty: 1, price: total, cost: 0, kind: 'labour')]);
    final a = await Db.saveSale(sale(30, paid: 30, method: 'wallet'));
    expect((await Db.sale(a))!.due, 0);
    expect((await customer()).credit, 90);
    final b = await Db.saveSale(sale(40));
    expect((await customer()).credit, 50, reason: 'the debt nets against the credit');
    await Db.voidSale(a);
    expect((await customer()).credit, 80);
    await Db.voidSale(b);
    expect((await customer()).credit, 120);
    final ledger = await Db.partyLedger(await customer());
    expect(ledger.where((r) => r['type'] == 'topup').length, 1);
    expect(ledger.where((r) => r['type'] == 'bonus').length, 1);
  });

  test('the board counts and finds job cards', () async {
    final laptop = Gadget(partyId: huda.id, serial: 'PF3XK2LM', type: 'laptop', brand: 'Lenovo', model: 'ThinkPad T14');
    await Db.saveGadget(laptop);
    final late = await checkIn(device: laptop, promised: DateTime.now().subtract(const Duration(hours: 2)));
    final ready = await checkIn();
    await Db.setJobStatus(ready.id!, 'ready');
    final waiting = await checkIn();
    await Db.setJobStatus(waiting.id!, 'approval');
    final b = await Db.board();
    expect(b.late, greaterThanOrEqualTo(1));
    expect(b.ready, greaterThanOrEqualTo(1));
    expect(b.approval, greaterThanOrEqualTo(1));
    expect(b.received, greaterThanOrEqualTo(1));
    expect(b.inShop, b.received + b.approval + b.repair + b.ready);
    final inShop = await Db.jobs(statuses: ['received', 'diagnosis', 'approval', 'repair', 'parts']);
    expect(inShop.first.id, late.id, reason: 'late job cards first');
    expect(inShop.first.gadgetType, 'laptop');
    expect((await Db.jobs(q: 'pf3xk2')).single.id, late.id);
    expect((await Db.jobs(q: 'ThinkPad')).single.id, late.id);
    expect((await Db.jobs(q: '0551234567')).length, greaterThanOrEqualTo(3));
    expect((await Db.jobByCode('JOB${ready.id}'))?.id, ready.id);
    expect((await Db.jobByCode(ticketOf(ready.id)))?.id, ready.id);
    expect((await Db.jobByCode('PF3X-K2LM'))?.id, late.id, reason: 'a serial opens its device\'s job card');
    expect(await Db.jobByCode('nothing'), isNull);
  });

  test('a booking becomes a job card and is cancelled with it', () async {
    final j = await checkIn();
    await Db.saveAppointment(
        Appointment(start: DateTime.now(), name: 'Huda', kind: 'delivery', jobId: j.id, gadgetId: iphone.id));
    final trips = await Db.jobAppointments(j.id!);
    expect(trips.single.serial, '356938035643809');
    await Db.voidJob(j.id!);
    expect((await Db.jobAppointments(j.id!)).single.status, 'cancelled');
  });

  test('a customer is found by phone, whatever its format', () async {
    expect((await Db.customerByPhone('+966 55 123 4567'))?.id, huda.id);
    expect(await Db.customerByPhone('+966 55 123 4567', except: huda.id), isNull);
    expect(await Db.deleteParty(huda.id!), isFalse, reason: 'she has devices and job cards');
  });

  test('the counter sale cart: lines, discount and tax', () async {
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final glass = Product(id: 901, name: 'Screen protector', price: 25, kind: 'accessory', trackStock: true, stock: 10);
    final express = Product(id: 902, name: 'Express repair', price: 50, kind: 'other');
    final c = Cart();
    c.add(glass, qty: 4);
    c.add(glass);
    c.add(express);
    expect(c.lines.length, 2, reason: 'the same item merges');
    expect(c.lines.first.qty, 5);
    expect(c.itemsTotal, 25 * 5 + 50);
    c.discountPct = true;
    c.discountValue = 10;
    expect(c.discount, 17.5);
    expect(c.total, r2((175 - 17.5) * 1.15));
    expect(c.items().fold(0.0, (a, i) => a + i.total), c.subtotal);
    await app.set('tax_mode', 'none');
  });

  test('promised time: rounded up to the hour, urgent sooner', () async {
    await app.set('ready_hours', '24');
    await app.set('urgent_hours', '4');
    final t = DateTime(2026, 12, 7, 10, 20);
    expect(promisedAt(t), DateTime(2026, 12, 8, 11));
    expect(promisedAt(t, urgent: true), DateTime(2026, 12, 7, 15));
    expect(promisedAt(DateTime(2026, 12, 7, 10)), DateTime(2026, 12, 8, 10));
  });

  test('the job card, the quote, the receipt, the label, the history and the statement build', () async {
    final j = await checkIn();
    j.items.add(JobItem(name: 'iPhone 12 battery', kind: 'part', price: 180, warrantyDays: 180));
    j.items.add(JobItem(name: 'Back glass', kind: 'labour', price: 150, approved: false));
    await Db.saveJob(j);
    final full = (await Db.job(j.id))!;
    for (final pdf in [
      await jobCardPdf(full),
      await jobCardPdf(full, estimate: true),
      await intakeReceiptPdf(full, track: 'http://192.168.1.10:8787/t/${full.trackCode}'),
      await deviceLabelPdf(full),
      await historyPdf((await Db.gadget(iphone.id))!),
      await statementPdf(await customer()),
    ]) {
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    }
    expect(trackMessage(full, 'http://x/t/${full.trackCode}'), contains(full.trackCode!));
  });
}
