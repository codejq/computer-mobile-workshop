import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:repair_workshop/booking.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/workshop.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('booking confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      serial: '356938035643809',
      note: 'broken screen',
      staffName: 'Sami',
      jobId: 42,
      kind: 'service',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, contains('356938035643809'));
      expect(m, isNot(contains('{')));
      expect(m, isNot(contains('kind_')));
    }
    expect(confirm, contains('broken screen'));
    expect(confirm, isNot(remind));
  });

  test('a booking without a device or note leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(contains('  ')));
    expect(m, isNot(endsWith(' ')));
  });

  Job job() => Job(
        id: 42,
        date: DateTime(2026, 12, 9, 10),
        partyName: 'Huda',
        serial: '356938035643809',
        gadgetTitle: 'Apple iPhone 13 128 GB',
        trackCode: 'K7M2Q9XA',
        promisedAt: DateTime(2026, 12, 9, 18),
        items: [
          JobItem(name: 'iPhone 13 screen (OLED)', kind: 'part', price: 650),
          JobItem(name: 'Tempered glass', kind: 'labour', price: 25, approved: false),
        ],
      );

  test('job card messages fill every field', () {
    final j = job();
    for (final key in ['received_msg', 'ready_msg', 'estimate_msg', 'thanks_msg']) {
      final m = jobMessage(j, key: key);
      expect(m, contains('Huda'), reason: key);
      if (key != 'thanks_msg') expect(m, contains('Apple iPhone 13 128 GB'), reason: key);
      expect(m, isNot(contains('{')), reason: key);
    }
    expect(jobMessage(j, key: 'received_msg'), contains('00042'));
    expect(jobMessage(j, key: 'received_msg'), contains('K7M2Q9XA'));
    expect(jobMessage(j, key: 'unrepairable_msg', due: 30), contains('30'));
    expect(jobMessage(j, due: 100), contains('100'));
    final est = estimateText(j);
    expect(est, contains('iPhone 13 screen (OLED)'));
    expect(est, contains('Tempered glass'), reason: 'the estimate lists every line');
    expect(est, contains('675'));
    final track = trackMessage(j, 'http://192.168.1.10:8787/t/K7M2Q9XA');
    expect(track, contains('http://192.168.1.10:8787/t/K7M2Q9XA'));
    expect(track, isNot(contains('{')));
  });

  test('the service reminder fills every field', () {
    final v = Gadget(
        serial: 'PF3XK2LM', type: 'laptop', partyName: 'Huda', brand: 'Lenovo', model: 'ThinkPad T14', nextServiceDate: DateTime(2027, 3, 1));
    final m = serviceDueMessage(v);
    expect(m, contains('Lenovo ThinkPad T14'));
    expect(m, contains('2027/03/01'));
    expect(m, isNot(contains('{')));
  });

  test('a booking round trips through the database map', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        jobId: 4,
        gadgetId: 9,
        address: 'Olaya',
        reminded: true,
        kind: 'delivery');
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    expect(a.trip, isTrue);
    final b = Appointment.fromMap({...a.toMap(), 'id': 5, 'staff_name': 'Sami', 'serial': '356938035643809'});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffName, 'Sami');
    expect(b.jobId, 4);
    expect(b.gadgetId, 9);
    expect(b.serial, '356938035643809');
    expect(b.reminded, isTrue);
    expect(b.kind, 'delivery');
    expect(b.open, isTrue);
    expect(Appointment.fromMap({'start': '2026-01-01T08:00:00.000'}).kind, 'service');
    expect(Appointment(start: DateTime(2026), name: '').trip, isFalse);
  });

  test('invoice and job card lines keep kind, note, staff, commission and warranty', () {
    final it = SaleItem(
        name: 'iPhone 12 battery', qty: 1, price: 180, cost: 95, kind: 'part', note: 'BAT-IP12', staffId: 3, commissionPct: 5, warrantyDays: 180, unitId: 8);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.kind, 'part');
    expect(back.note, 'BAT-IP12');
    expect(back.staffId, 3);
    expect(back.commissionPct, 5);
    expect(back.staffName, 'Sara');
    expect(back.warrantyDays, 180);
    expect(back.unitId, 8);
    expect(back.hasWarranty, isTrue);
    final j = JobItem(name: 'Tempered glass', kind: 'labour', price: 25, approved: false, staffId: 2, staffName: 'Ali');
    final jb = JobItem.fromMap({...j.toMap(), 'staff_name': 'Ali'});
    expect(jb.approved, isFalse);
    expect(jb.kind, 'labour');
    expect(j.copy().staffName, 'Ali');
    expect(j.toSaleItem().kind, 'labour');
  });

  test('a price list item round trips', () {
    final p = Product(
        name: 'iPhone 13 screen', kind: 'part', barcode: 'SCR-IP13', brand: 'Apple', price: 650, warrantyDays: 90, compat: 'iPhone 13');
    final back = Product.fromMap({...p.toMap(), 'id': 1});
    expect(back.kind, 'part');
    expect(back.brand, 'Apple');
    expect(back.warrantyDays, 90);
    expect(back.compat, 'iPhone 13');
    expect(back.isPart, isTrue);
    expect(Product(name: 'Data recovery', kind: 'labour', hours: 2).isLabour, isTrue);
    final phone = Product.fromMap(
        {...Product(name: 'iPhone 12 (Used)', kind: 'device', condition: 'used', serialized: true).toMap(), 'id': 2});
    expect(phone.isDevice, isTrue);
    expect(phone.used, isTrue);
    expect(phone.serialized, isTrue);
  });

  test('the job card moves through the workshop', () {
    Job j(String st) => Job(date: DateTime(2026), status: st);
    expect(j('received').nextStatus, 'diagnosis');
    expect(j('diagnosis').nextStatus, 'approval');
    expect(j('approval').nextStatus, 'repair');
    expect(j('parts').nextStatus, 'repair');
    expect(j('repair').nextStatus, 'ready');
    expect(j('ready').nextStatus, 'delivered');
    expect(j('delivered').nextStatus, isNull);
    expect(Job(date: DateTime(2026), voided: true).nextStatus, isNull);
    final late = Job(date: DateTime(2026), promisedAt: DateTime(2026, 1, 2));
    expect(late.isLate(DateTime(2026, 1, 3)), isTrue);
    expect(late.isLate(DateTime(2026, 1, 1)), isFalse);
    expect(Job(date: DateTime(2026), status: 'ready', promisedAt: DateTime(2026, 1, 2)).isLate(DateTime(2026, 2)), isFalse);
    expect(Job(id: 7, date: DateTime(2026)).ticket, '00007');
  });

  test('a job card round trips with its inspection', () {
    final j = Job(
        date: DateTime(2026, 12, 9),
        partyId: 1,
        gadgetId: 2,
        battery: 74,
        accessories: ['charger', 'bag'],
        powersOn: false,
        waterDamage: true,
        dataConsent: true,
        inspection: {'touch': 'fault', 'display': 'fault', 'wifi': 'na'},
        urgent: true,
        warrantyOf: 5,
        trackCode: 'K7M2Q9XA');
    final b = Job.fromMap(
        {...j.toMap(), 'id': 9, 'serial': 'C02X1234', 'brand': 'Apple', 'model': 'MacBook Air', 'storage': '256 GB', 'gadget_type': 'laptop'});
    expect(b.inspection, {'touch': 'fault', 'display': 'fault', 'wifi': 'na'});
    expect(b.findings, ['display', 'touch'], reason: 'in the checklist order');
    expect(b.battery, 74);
    expect(b.accessories, ['charger', 'bag']);
    expect(b.powersOn, isFalse);
    expect(b.waterDamage, isTrue);
    expect(b.dataConsent, isTrue);
    expect(b.urgent, isTrue);
    expect(b.warranty, isTrue);
    expect(b.gadgetTitle, 'Apple MacBook Air 256 GB');
    expect(b.gadgetType, 'laptop');
    expect(b.trackCode, 'K7M2Q9XA');
    expect(Job.decodeInspection('not json'), isEmpty);
  });

  test('a device: title, serial key and maintenance due', () {
    final v = Gadget(
        serial: 'c02x-1234', type: 'laptop', brand: 'Apple', model: 'MacBook Air', storage: '256 GB', nextServiceDate: DateTime(2026, 6, 1));
    expect(v.title, 'Apple MacBook Air 256 GB');
    expect(v.label, 'Apple MacBook Air 256 GB · c02x-1234');
    expect(v.hasImei, isFalse);
    expect(Gadget(serial: '1', type: 'phone').hasImei, isTrue);
    expect(Gadget.serialKey(' c02x 1234 '), 'C02X1234');
    expect(v.serviceDue(DateTime(2026)), isFalse);
    expect(v.serviceDue(DateTime(2026, 6, 2)), isTrue);
    final back = Gadget.fromMap({...v.toMap(), 'id': 3});
    expect(back.serial, 'c02x-1234');
    expect(back.type, 'laptop');
    expect(back.storage, '256 GB');
    expect(v.toMap()['serial_key'], 'C02X1234');
    expect(Gadget(serial: 'X').title, '');
  });
}
